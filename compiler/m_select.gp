// Traduit les instructions simples d'une fonction en instructions x86-64, une fois leurs registres choisis.
import m_ir;
import m_registers;
import m_x64;

// Une valeur à mettre dans un registre, avec d'autres, comme si tout se faisait en même temps.
private struct Transfer {
    to: int;
    from: int = -1;             // un registre
    memory: Memory? = null;
    number: int = 0;
}

private method(int) conditionOf(t: Test) {
    return match (t) {
        Equal => 4; NotEqual => 5; Less => 12; GreaterEqual => 13; LessEqual => 14; Greater => 15;
        Below => 2; AboveEqual => 3; BelowEqual => 6; Above => 7;
    };
}

class Selector {
    let m: Machine;
    let r: Routine;
    let al: Allocator;
    let blocks: DataBlock[];
    let reals: RealNumbers;
    private let slotPlaces: int[] = [];     // où commence chaque emplacement, depuis rsp
    private var spillPlace: int = 0;
    private var aroundPlace: int = 0;       // où un appel rare range les registres qui servent encore
    private var frame: int = 0;
    private let saved: int[] = [];
    let note: FunctionNote? = null;         // avec --debug

    // rsp vient de changer.
    private method height(size: int) { note?.heights?.push(Height { at: m.code.length, size: size }); }

    method run() {
        var size = 0;
        for (let x in r.code) {     // les arguments qui n'ont pas trouvé de registre
            if (x.step is CallC) { size = max(size, if (r.isWindows) max(r.lists[x.c].length, 4) * 8 else x.scale * 8); }
            if (!(x.step is Call or CallAt)) { continue; }
            var wholes = 0; var reals = 0;
            for (let v in r.lists[x.c]) { if (r.reals[v]) { reals++; } else { wholes++; } }
            size = max(size, (max(wholes - 6, 0) + max(reals - 8, 0)) * 8);
        }
        for (let s in r.slots) { slotPlaces.push(size); size += (s + 7) / 8 * 8; }
        spillPlace = size;
        size += al.spillCount * 8;
        aroundPlace = size;
        size += al.aroundCount * 8;
        // gdb ne reconnaît le début d'une méthode que si elle range rsp dans rbp : sinon, y entrer pas à pas montrerait ses paramètres trop tôt.
        let isFramed = r.file != NONE;
        if (isFramed) { saved.push(RBP); }
        for (let q in KEPT) { if (al.used[q]) { saved.push(q); } }
        if ((size + saved.length * 8) % 16 != 8) { size += 8; }
        frame = size;
        m.begin(r.depths.length);
        isBare = canWait();
        if (!isBare) { settle(isFramed); }
        receive();
        var i = 0;
        while (i < r.code.length) {
            if (isBare && i == r.entry) { isBare = false; settle(false); tested = NONE; }
            if (!al.dead[i]) {
                let before = tested;
                tested = NONE;
                if (before != NONE) {
                    let count = writeSigned(i, r.code[i], before);
                    if (count > 0) { i += count; continue; }
                }
                let kept = al.around[i];
                if (kept != null) {
                    for (let k, q in kept) { if (q >= 16) { m.storeReal(aroundOf(k), q - 16, 8); } else { m.store(aroundOf(k), q, 8); } }
                }
                i += write(i);
                if (kept != null) {
                    for (let k, q in kept) { if (q >= 16) { m.loadReal(q - 16, aroundOf(k), 8); } else { m.load(q, aroundOf(k), 8); } }
                }
            }
            i++;
        }
        m.finish(note == null);
    }

    // Le début de la fonction peut-il se passer de la place qu'elle prend d'habitude sur la pile ? Voir splitStart, dans m_optimize.gp.
    private var isBare: bool = false;
    private method(bool) canWait() {
        if (r.entry == 0 || frame == 0 && saved.length == 0) { return false; }
        let isFine = (v: int) => v < 0 || homeOf(v) <= NOWHERE || homeOf(v) >= 0 && (r.reals[v] || !KEPT.contains(homeOf(v)));
        for (let i in 0..<r.entry) {
            let x = r.code[i];
            if (al.dead[i]) { continue; }
            if (!isFine(x.to) || !isFine(x.a) || !isFine(x.b) || readsThird(x.step) && !isFine(x.c)) { return false; }
        }
        return r.params.all(isFine);
    }

    private method settle(isFramed: bool) {
        note?.saved?.pushAll(saved);
        for (let i, q in saved) {
            m.push(q); height(16 + i * 8);
            if (isFramed && i == 0) { m.move(RBP, RSP); }
        }
        // Windows n'agrandit la pile que page par page, quand on en touche une nouvelle : il ne faut en sauter aucune.
        if (r.isWindows && frame >= 4096) {
            m.set(R11, frame / 4096);
            let again = m.code.length;
            m.applyNumber(0x29, RSP, 4096);
            m.store(Memory { base: RSP }, R11, 8);
            m.applyNumber(0x29, R11, 1);
            m.raw([0x75, again - m.code.length - 2 & 0xFF]);
            if (frame % 4096 > 0) { m.applyNumber(0x29, RSP, frame % 4096); }
        }
        else if (frame > 0) { m.applyNumber(0x29, RSP, frame); height(frame + saved.length * 8 + 8); }
    }

    private method(Memory) aroundOf(k: int) { return Memory { base: RSP, offset: aroundPlace + k * 8 }; }

    private method leave() {
        if (isBare) { m.leave(); return; }
        if (frame > 0) { m.applyNumber(0x01, RSP, frame); height(saved.length * 8 + 8); }
        for (let i in saved.length - 1..0 by -1) { m.pop(saved[i]); height(i * 8 + 8); }
        m.leave();
        height(frame + saved.length * 8 + 8);
    }

    // --- Où est chaque chose ---

    private method(int) homeOf(v: int) { return if (v >= 0) al.homes[v] else NOWHERE; }
    private method(Memory) spillOf(home: int) {
        if (home <= WRITTEN) { return Memory { block: reals.number, offset: reals.placeOf(al.written[WRITTEN - home]) }; }
        return Memory { base: RSP, offset: spillPlace + (-1 - home) * 8 };
    }

    // Le registre qui contient v : le sien, ou celui-ci, où l'on vient de la mettre.
    private method(int) whole(v: int, spare: int) {
        let home = homeOf(v);
        if (home >= 0) { return home; }
        m.load(spare, spillOf(home), 8);
        return spare;
    }
    private method(int) sizeIn(v: int) { return if (al.isWide[v]) 16 else 8; }
    private method(int) real(v: int, spare: int) {
        let home = homeOf(v);
        if (home >= 0) { return home; }
        m.loadReal(spare, spillOf(home), sizeIn(v));
        return spare;
    }
    private method(int) target(v: int, spare: int) { return if (homeOf(v) >= 0) homeOf(v) else spare; }
    // Le résultat est dans ce registre : il va en mémoire, si c'est là qu'on l'attend.
    private method keep(v: int, from: int) {
        let home = homeOf(v);
        if (home >= 0) { m.move(home, from); } else if (home != NOWHERE) { m.store(spillOf(home), from, 8); }
    }
    private method keepReal(v: int, from: int) {
        let home = homeOf(v);
        if (home >= 0) { m.moveReal(home, from); } else if (home != NOWHERE) { m.storeReal(spillOf(home), from, sizeIn(v)); }
    }

    // La mémoire que désigne cette instruction. Peut se servir de r11 et de r10.
    private method(Memory) placeOf(x: Ins) {
        let index = if (x.b >= 0) whole(x.b, R10) else -1;
        if (isBlock(x.a)) { return Memory { block: blockOf(x.a), index: index, scale: x.scale, offset: x.n, isLocal: blocks[blockOf(x.a)].isLocal }; }
        if (isSlot(x.a)) { return Memory { base: RSP, index: index, scale: x.scale, offset: slotPlaces[slotOf(x.a)] + x.n }; }
        return Memory { base: whole(x.a, R11), index: index, scale: x.scale, offset: x.n };
    }

    // --- Plusieurs valeurs à la fois ---

    private method(Transfer) transfer(to: int, v: int) {
        let n = r.numbers[v];
        if (n != null) { return Transfer { to: to, number: n }; }
        let home = homeOf(v);
        return if (home >= 0) Transfer { to: to, from: home } else Transfer { to: to, memory: spillOf(home) };
    }

    // `spare` : un registre libre, pour deux valeurs qui échangent leur place.
    private method carry(all: Transfer[], isReal: bool, spare: int) {
        let left = all.filter(t => t.from >= 0 && t.from != t.to);
        let move = (to: int, from: int) => { if (isReal) { m.moveReal(to, from); } else { m.move(to, from); } };
        while (left.length > 0) {
            var isStuck = true;
            for (let i in 0..<left.length) {
                let to = left[i].to;
                if (left.any(t => t.from == to)) { continue; }
                move(to, left[i].from);
                left.removeAt(i);
                isStuck = false;
                break;
            }
            if (!isStuck) { continue; }
            let from = left[0].from;
            move(spare, from);
            for (let i in 0..<left.length) { if (left[i].from == from) { left[i].from = spare; } }
        }
        for (let t in all) {
            if (t.from >= 0) { continue; }
            if (let place = t.memory) { if (isReal) { m.loadReal(t.to, place, 8); } else { m.load(t.to, place, 8); } }
            else { m.set(t.to, t.number); }
        }
    }

    private method receive() {
        var stack = frame + saved.length * 8 + 8;
        let wholes: Transfer[] = []; let reals: Transfer[] = [];
        var w = 0; var f = 0;
        for (let k, p in r.params) {    // d'abord ceux qui vont en mémoire
            let home = homeOf(p);
            let isReal = r.reals[p];
            let from = if (k >= r.params.length - r.stacked) -1 else if (isReal) (if (f < 8) f else -1) else if (w < 6) GIVEN[w] else -1;
            if (isReal) { f++; } else { w++; }
            if (from < 0) { stack += 8; }
            if (home == NOWHERE || !al.arrives[k]) { continue; }
            if (from < 0) {
                let place = Memory { base: RSP, offset: stack - 8 };
                if (home < 0) { m.load(R11, place, 8); m.store(spillOf(home), R11, 8); }
                else if (isReal) { reals.push(Transfer { to: home, memory: place }); }
                else { wholes.push(Transfer { to: home, memory: place }); }
            } else if (home < 0) {
                if (isReal) { m.storeReal(spillOf(home), from, 8); } else { m.store(spillOf(home), from, 8); }
            } else if (isReal) { reals.push(Transfer { to: home, from: from }); }
            else { wholes.push(Transfer { to: home, from: from }); }
        }
        carry(wholes, false, R11);
        carry(reals, true, 15);
    }

    // Met chaque argument là où l'attend la fonction appelée. `code` : le registre qui en contient l'adresse, ou NONE.
    // `stacked` : combien des derniers vont sur la pile dans tous les cas.
    private method give(args: int[], stacked: int) {
        let wholes: Transfer[] = []; let reals: Transfer[] = [];
        var stack = 0;
        for (let k, v in args) {
            let isReal = r.reals[v];
            let isStacked = k >= args.length - stacked;
            if (isReal && !isStacked && reals.length < 8) { reals.push(transfer(reals.length, v)); }
            else if (!isReal && !isStacked && wholes.length < 6) { wholes.push(transfer(GIVEN[wholes.length], v)); }
            else {
                let place = Memory { base: RSP, offset: stack };
                stack += 8;
                if (isReal) { m.storeReal(place, real(v, 15), 8); }
                else if (let n = r.numbers[v]) { m.set(R11, n); m.store(place, R11, 8); }
                else { m.store(place, whole(v, R11), 8); }
            }
        }
        carry(wholes, false, R11);
        carry(reals, true, 15);
    }

    // De même pour une fonction de Windows, qui attend aussi de la place sur la pile pour ses quatre premiers arguments.
    private method giveWindows(args: int[]) {
        let all: Transfer[] = [];
        for (let k, v in args) {
            if (k < WINDOWS.length) { all.push(transfer(WINDOWS[k], v)); continue; }
            let place = Memory { base: RSP, offset: k * 8 };
            if (let n = r.numbers[v]) { m.set(R11, n); m.store(place, R11, 8); }
            else { m.store(place, whole(v, R11), 8); }
        }
        carry(all, false, R11);
    }

    // --- Instructions ---

    // Renvoie le nombre d'instructions suivantes déjà traduites avec celle-ci.
    private method(int) write(i: int) {
        let x = r.code[i];
        match (x.step) {
            Nothing => {}
            Number => { let to = target(x.to, R11); m.set(to, x.n); keep(x.to, to); }
            Real => {
                let to = target(x.to, 15);
                if (x.n == 0) { m.exclusiveReal(to, to); }
                else { m.set(R11, x.n); m.bitsToReal(to, R11); }
                keepReal(x.to, to);
            }
            Copy => {
                if (r.reals[x.to]) { keepReal(x.to, real(x.a, target(x.to, 15))); }
                else { keep(x.to, whole(x.a, target(x.to, R11))); }
            }
            Add, Subtract, And, Or, Xor => writeSimple(x);
            Multiply => writeMultiply(x);
            ShiftLeft, ShiftRight, ShiftZero => {
                let kind = match (x.step) { ShiftLeft => 4; ShiftRight => 7; else => 5; };
                if (x.b < 0) {
                    let to = target(x.to, R11);
                    m.move(to, whole(x.a, to));
                    m.shift(kind, to, x.n & 63);
                    keep(x.to, to);
                } else {
                    m.move(R11, whole(x.a, R11));
                    m.move(RCX, whole(x.b, RCX));
                    m.shiftBy(kind, R11);
                    keep(x.to, R11);
                }
            }
            Divide, Modulo, DivideWhole, ModuloWhole => {
                if (x.b >= 0) { m.move(R11, whole(x.b, R11)); } else { m.set(R11, x.n); }
                m.move(RAX, whole(x.a, RAX));
                if (x.step is Divide or Modulo) { m.extendSign(); m.alone(7, R11); }
                else { m.set(RDX, 0); m.alone(6, R11); }
                keep(x.to, if (x.step is Divide or DivideWhole) RAX else RDX);
            }
            MultiplyHigh => {
                m.move(R11, whole(x.b, R11));
                m.move(RAX, whole(x.a, RAX));
                m.alone(4, R11);
                keep(x.to, RDX);
            }
            MultiplySigned => {
                m.set(R11, x.n);
                m.move(RAX, whole(x.a, RAX));
                m.alone(5, R11);
                keep(x.to, RDX);
            }
            Negate, Invert => {
                let to = target(x.to, R11);
                m.move(to, whole(x.a, to));
                m.alone(if (x.step is Negate) 3 else 2, to);
                keep(x.to, to);
            }
            LowestBit => { let to = target(x.to, R11); m.lowestBit(to, whole(x.a, R11)); keep(x.to, to); }
            HighestBit => { let to = target(x.to, R11); m.highestBit(to, whole(x.a, R11)); keep(x.to, to); }
            RealAdd => writeReal(0x58, x, true);
            RealMultiply => writeReal(0x59, x, true);
            RealSubtract => writeReal(0x5C, x, false);
            RealDivide => writeReal(0x5E, x, false);
            RealNegate, RealAbsolute => {
                let sign = if (x.size == 4) 1 << 31 else 1 << 63;
                let isNegate = x.step is RealNegate;
                let to = target(x.to, 15);
                m.moveReal(to, real(x.a, to));
                m.applyBits(if (isNegate) 0x57 else 0x54, to, Memory { block: reals.number, offset: reals.twinOf(if (isNegate) sign else ~sign) });
                keepReal(x.to, to);
            }
            Pair => unite(x);
            Half => { let to = target(x.to, R11); let a = real(x.a, 15); if (x.n == 1) { m.second(15, a); } m.realToBits(to, if (x.n == 1) 15 else a); keep(x.to, to); }
            PairAdd => writePair(0xD4, x, true);
            PairSubtract => writePair(0xFB, x, false);
            PairAnd => writePair(0xDB, x, true);
            PairOr => writePair(0xEB, x, true);
            PairXor => writePair(0xEF, x, true);
            PairLeft, PairRight => {
                let to = target(x.to, 15);
                m.moveReal(to, real(x.a, to));
                m.shiftPair(if (x.step is PairLeft) 6 else 2, to, x.n);
                keepReal(x.to, to);
            }
            SquareRoot => { let to = target(x.to, 15); m.applyReal(0x51, to, real(x.a, 15), x.size); keepReal(x.to, to); }
            ToReal => {
                let to = target(x.to, 15);
                m.exclusiveReal(to, to);
                m.toReal(to, whole(x.a, R11), x.size);
                keepReal(x.to, to);
            }
            ToWhole => { let to = target(x.to, R11); m.toWhole(to, real(x.a, 15), x.size); keep(x.to, to); }
            Resize => { let to = target(x.to, 15); m.resize(to, real(x.a, 15), x.size); keepReal(x.to, to); }
            BitsToReal => { let to = target(x.to, 15); m.bitsToReal(to, whole(x.a, R11)); keepReal(x.to, to); }
            RealToBits => { let to = target(x.to, R11); m.realToBits(to, real(x.a, 15)); keep(x.to, to); }
            Load => {
                let place = placeOf(x);
                if (r.reals[x.to]) { let to = target(x.to, 15); m.loadReal(to, place, x.size); keepReal(x.to, to); }
                else { let to = target(x.to, R11); m.load(to, place, x.size); keep(x.to, to); }
            }
            Store => {
                if (r.reals[x.c]) { m.storeReal(placeOf(x), real(x.c, 15), x.size); return 0; }
                if (homeOf(x.c) >= 0) { m.store(placeOf(x), homeOf(x.c), x.size); return 0; }
                var place = placeOf(x);
                if (place.base == R11 && place.index == R10) { m.address(R11, place); place = Memory { base: R11 }; }
                let spare = if (place.base == R11) R10 else R11;
                m.store(place, whole(x.c, spare), x.size);
            }
            StoreNumber => m.storeNumber(placeOf(x), x.c, x.size);
            AddNumber => m.applyNumberTo(0x01, placeOf(x), x.c, x.size);
            Exchange => {
                let place = Memory { base: whole(x.a, R10), offset: x.n };
                m.move(R11, whole(x.c, R11));
                m.exchange(place, R11);
                keep(x.to, R11);
            }
            AddTogether => m.addTogether(Memory { base: whole(x.a, R10), offset: x.n }, whole(x.c, R11));
            CountDown => { m.applyNumberTo(0x29, placeOf(x), 1, x.size); m.jumpIf(4, x.c); }
            Address => { let to = target(x.to, R11); m.address(to, placeOf(x)); keep(x.to, to); }
            Function => { let to = target(x.to, R11); m.function(to, x.n); keep(x.to, to); }
            Call => { give(r.lists[x.c], 0); m.call(x.n); receiveResult(x); }
            CallAt => {
                // r10 garde l'adresse pendant que les arguments prennent leur place.
                m.move(R10, whole(x.a, R10));
                give(r.lists[x.c], 0);
                m.callAt(R10);
                receiveResult(x);
            }
            CallC => {
                m.move(R10, whole(x.a, R10));
                let all = r.lists[x.c];
                if (r.isWindows) {
                    giveWindows(all);
                    m.callAt(R10);
                    receiveResult(x);
                    return 0;
                }
                give(all, x.scale);
                m.set(RAX, all.slice(0, all.length - x.scale).filter(v => r.reals[v]).length);      // ce que demandent printf et ses pareilles
                m.callAt(R10);
                if (x.n > 0) {
                    let place = Memory { base: RSP, offset: slotPlaces[x.n - 1] };
                    m.store(place, RAX, 8);
                    m.store(place with { offset: place.offset + 8 }, RDX, 8);
                    m.storeReal(place with { offset: place.offset + 16 }, 0, 8);
                    m.storeReal(place with { offset: place.offset + 24 }, 1, 8);
                }
                receiveResult(x);
            }
            System => {
                let all: Transfer[] = [];
                for (let k, v in r.lists[x.c]) { all.push(transfer(SYSTEM[k], v)); }
                carry(all, false, R11);
                m.system();
                keep(x.to, RAX);
            }
            MoveBytes => {
                carry([transfer(RDI, x.a), transfer(RSI, x.b), transfer(RCX, x.c)], false, R11);
                m.raw([0xF3, 0xA4]);
            }
            FillBytes => {
                carry([transfer(RDI, x.a), transfer(RAX, x.b), transfer(RCX, x.c)], false, R11);
                m.raw([0xF3, 0xAA]);
            }
            Label => m.place(x.n);
            Mark => {
                let place = if (x.a == NONE) 0 else if (isSlot(x.a)) slotPlaces[slotOf(x.a)] else spillPlace + (-1 - homeOf(x.a)) * 8;
                note?.marks?.push(Mark { at: m.code.length, kind: x.c, value: x.n, place: place, column: x.size });
            }
            Jump => { if (!leadsTo(i + 1, x.n)) { m.jump(x.n); } }
            Branch => return writeBranch(i, x);
            BranchReal => return writeRealBranch(i, x);
            SetIf => {
                let to = target(x.to, R11);
                // Vider d'abord le registre vaut mieux que l'élargir ensuite : il n'attend alors plus rien de ce qu'il contenait.
                let isFree = homeOf(x.a) >= 0 && homeOf(x.a) != to && (x.b < 0 || homeOf(x.b) >= 0 && homeOf(x.b) != to);
                if (isFree) { m.set(to, 0); }
                compare(x);
                m.setIf(conditionOf(x.test), to);
                if (!isFree) { m.widenByte(to, to); }
                keep(x.to, to);
            }
            SetIfReal => writeRealTest(x);
            Return => {
                if (x.n > 0) {
                    let place = Memory { base: RSP, offset: slotPlaces[x.n - 1] };
                    m.load(RAX, place, 8);
                    m.load(RDX, place with { offset: place.offset + 8 }, 8);
                    m.loadReal(0, place with { offset: place.offset + 16 }, 8);
                    m.loadReal(1, place with { offset: place.offset + 24 }, 8);
                }
                if (x.a >= 0) { if (r.reals[x.a]) { m.moveReal(0, real(x.a, 0)); } else { m.move(RAX, whole(x.a, RAX)); } }
                leave();
            }
            Stop => m.stop();
        }
        return 0;
    }

    private method receiveResult(x: Ins) {
        if (x.to < 0) { return; }
        if (r.reals[x.to]) { keepReal(x.to, 0); } else { keep(x.to, RAX); }
    }

    // L'étiquette n est-elle juste après ?
    private method(bool) leadsTo(from: int, n: int) {
        var i = from;
        while (i < r.code.length) {
            if (r.code[i].step is Label) { if (r.code[i].n == n) { return true; } }
            else if (!al.dead[i]) { return false; }
            i++;
        }
        return false;
    }

    private method writeSimple(x: Ins) {
        let op = match (x.step) { Add => 0x01; Subtract => 0x29; And => 0x21; Or => 0x09; else => 0x31; };
        let home = homeOf(x.to);
        // Une valeur gardée en mémoire change sur place.
        if (home < 0 && home == homeOf(x.a) && home != NOWHERE) {
            if (x.b < 0) { m.applyNumberTo(op, spillOf(home), x.n, 8); }
            else { m.applyTo(op, spillOf(home), whole(x.b, R11)); }
            tested = x.to;
            return;
        }
        let to = target(x.to, R11);
        if (x.b < 0) {
            let a = whole(x.a, to);
            let n = if (x.step is Subtract) -x.n else x.n;
            if (a != to && x.step is Add or Subtract && n <= 0x7FFFFFFF) { m.address(to, Memory { base: a, offset: n }); }
            else { m.move(to, a); m.applyNumber(op, to, x.n); tested = x.to; }
            keep(x.to, to);
            return;
        }
        let b = homeOf(x.b);
        if (b == to) {
            if (x.step is Subtract && homeOf(x.a) == to) { m.set(to, 0); }
            else if (x.step is Subtract) { m.alone(3, to); m.apply(0x01, to, whole(x.a, R10)); }
            else if (homeOf(x.a) >= 0) { m.apply(op, to, homeOf(x.a)); }
            else { m.applyFrom(op, to, spillOf(homeOf(x.a))); }
        } else {
            let a = whole(x.a, to);
            if (a != to && b >= 0 && x.step is Add) { m.address(to, Memory { base: a, index: b }); }
            else {
                m.move(to, a);
                if (b >= 0) { m.apply(op, to, b); } else { m.applyFrom(op, to, spillOf(b)); }
            }
        }
        keep(x.to, to);
    }

    private method writeMultiply(x: Ins) {
        let to = target(x.to, R11);
        if (x.b < 0) {
            let a = whole(x.a, to);
            if (x.n > 0 && (x.n & (x.n - 1)) == 0) { m.move(to, a); if (x.n > 1) { m.shift(4, to, x.n.lowestBit()!); } }
            else if (x.n is 3 or 5 or 9) { m.address(to, Memory { base: a, index: a, scale: x.n - 1 }); }
            else { m.multiplyNumber(to, a, x.n); }
        } else {
            let first = if (homeOf(x.b) == to) x.b else x.a;
            let second = if (first == x.b) x.a else x.b;
            m.move(to, whole(first, to));
            if (homeOf(second) >= 0) { m.multiply(to, homeOf(second)); } else { m.multiplyFrom(to, spillOf(homeOf(second))); }
        }
        keep(x.to, to);
    }

    // Deux nombres à la fois. Une valeur gardée en mémoire passe par un registre : son adresse n'est pas toujours un multiple de 16.
    private method writePair(op: int, x: Ins, isEither: bool) {
        let a = real(x.a, 15); let b = real(x.b, 14);
        var to = target(x.to, 15);
        if (b == to && isEither) { m.applyReal(op, to, a, 16); keepReal(x.to, to); return; }
        if (b == to) { to = 15; }
        m.moveReal(to, a);
        m.applyReal(op, to, b, 16);
        keepReal(x.to, to);
    }

    private method unite(x: Ins) {
        let put = (to: int, v: int) => { if (r.reals[v]) { m.moveReal(to, real(v, to)); } else { m.bitsToReal(to, whole(v, R11)); } };
        let isTwice = x.a == x.b;
        if (!isTwice) { put(14, x.b); }
        let to = target(x.to, 15);
        put(to, x.a);
        m.applyReal(0x14, to, if (isTwice) to else 14, 16);
        keepReal(x.to, to);
    }

    private method writeReal(op: int, x: Ins, isEither: bool) {
        if (x.size == 16) { writePair(op, x, isEither); return; }
        let b = homeOf(x.b);
        var to = target(x.to, 15);
        if (b == to && isEither) {
            let a = homeOf(x.a);
            if (a >= 0) { m.applyReal(op, to, a, x.size); } else { m.applyRealFrom(op, to, spillOf(a), x.size); }
            return;
        }
        if (b == to) { to = 15; }
        m.moveReal(to, real(x.a, to));
        if (b >= 0) { m.applyReal(op, to, b, x.size); } else { m.applyRealFrom(op, to, spillOf(b), x.size); }
        keepReal(x.to, to);
    }

    // --- Comparaisons ---

    private method compare(x: Ins) {
        let a = homeOf(x.a);
        if (x.b < 0) {
            if (a < 0) { m.applyNumberTo(0x39, spillOf(a), x.n, 8); }
            else if (x.n == 0) { m.test(a, a); }
            else { m.applyNumber(0x39, a, x.n); }
            return;
        }
        let b = homeOf(x.b);
        if (a >= 0 && b < 0) { m.applyFrom(0x39, a, spillOf(b)); }
        else if (a < 0) { m.applyTo(0x39, spillOf(a), whole(x.b, R11)); }
        else { m.apply(0x39, a, b); }
    }

    // Un saut par-dessus un autre saut : le premier devient inutile si l'on inverse le test.
    private method(int?) detour(i: int, label: int) {
        if (i + 1 >= r.code.length || !(r.code[i + 1].step is Jump) || !leadsTo(i + 2, label)) { return null; }
        return r.code[i + 1].n;
    }

    // Le calcul que l'on vient d'écrire dit déjà si son résultat est nul ou négatif : inutile de le comparer à 0.
    private var tested: int = NONE;
    private method(int) writeSigned(i: int, x: Ins, v: int) {
        if (!(x.step is Branch) || x.a != v || x.b >= 0 || x.n != 0 || leadsTo(i + 1, x.c)) { return 0; }
        let condition = match (x.test) { Equal => 4; NotEqual => 5; Less => 8; GreaterEqual => 9; else => -1; };
        if (condition < 0) { return 0; }
        if (let label = detour(i, x.c)) { m.jumpIf(condition ^ 1, label); return 2; }
        m.jumpIf(condition, x.c);
        return 1;
    }

    private method(int) writeBranch(i: int, x: Ins) {
        if (leadsTo(i + 1, x.c)) { return 0; }
        compare(x);
        if (let label = detour(i, x.c)) { m.jumpIf(conditionOf(opposite(x.test)), label); return 1; }
        m.jumpIf(conditionOf(x.test), x.c);
        return 0;
    }

    // Compare, et renvoie la condition à tester. « < » s'écrit à l'envers : nan ne le vérifie alors jamais.
    private method(int) compareReals(x: Ins) {
        let isBack = x.test is Less or LessEqual;
        let a = if (isBack) x.b else x.a; let b = if (isBack) x.a else x.b;
        if (homeOf(b) >= 0) { m.compareReal(real(a, 14), homeOf(b), x.size); } else { m.compareRealFrom(real(a, 14), spillOf(homeOf(b)), x.size); }
        return match (x.test) { Less, Greater => 7; LessEqual, GreaterEqual => 3; NotEqual => 5; else => 4; };
    }

    private method(int) writeRealBranch(i: int, x: Ins) {
        if (leadsTo(i + 1, x.c)) { return 0; }
        let condition = compareReals(x);
        var isNot = x.n == 1;
        var label = x.c;
        let other = detour(i, x.c);
        if (other != null) { isNot = !isNot; label = other; }
        if (condition is 4 or 5) {
            if ((condition == 4) != isNot) {        // égaux : ZF, mais pas avec nan
                let skip = m.label();
                m.jumpIf(10, skip);
                m.jumpIf(4, label);
                m.place(skip);
            } else { m.jumpIf(10, label); m.jumpIf(5, label); }
        } else { m.jumpIf(if (isNot) condition ^ 1 else condition, label); }
        return if (other != null) 1 else 0;
    }

    private method writeRealTest(x: Ins) {
        let condition = compareReals(x);
        let to = target(x.to, R11);
        if (condition == 4) { m.setIf(11, R10); m.setIf(4, to); m.widenByte(R10, R10); m.widenByte(to, to); m.apply(0x21, to, R10); }
        else if (condition == 5) { m.setIf(10, R10); m.setIf(5, to); m.widenByte(R10, R10); m.widenByte(to, to); m.apply(0x09, to, R10); }
        else { m.setIf(condition, to); m.widenByte(to, to); }
        keep(x.to, to);
    }
}
