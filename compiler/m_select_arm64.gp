// Traduit les instructions simples d'une fonction en instructions ARM64. Voir m_select.gp.
//
// Un calcul prend ses deux valeurs dans des registres et en remplit un troisième : ce qui est gardé en mémoire passe d'abord par l'un de ceux que
// personne ne reçoit, x16 et x17 pour les entiers, v31 et v30 pour les nombres à virgule.
import m_arm64;
import m_ir;
import m_machine;
import m_select;

private method(int) conditionOf(t: Test) {
    return match (t) {
        Equal => EQ; NotEqual => NE; Less => LT; GreaterEqual => GE; LessEqual => LE; Greater => GT;
        Below => LO; AboveEqual => HS; BelowEqual => LS; Above => HI;
        AddOver, SubOver => VS; AddFits, SubFits => VC; MulOver => NE; MulFits => EQ;
    };
}
// De même entre nombres à virgule : aucune n'est vraie avec nan, sauf « différent ».
private method(int) realConditionOf(t: Test) {
    return match (t) { Equal => EQ; NotEqual => NE; Less => MI; LessEqual => LS; Greater => GT; else => GE; };
}

private let MOST_AT_ONCE = 504;         // de combien la pile peut grandir pour que « stp » y range encore tous les registres

class Arm64Selector extends Selector {
    let m: Arm64;

    method run() {
        m.openFunction(r.depths.length);
        translate();
        m.finish();
    }

    // --- La place de la fonction ---

    protected override method(int) roomInC(x: Ins) { return x.scale * 8; }

    protected override method(int) prepare(size: int) {
        var isCalling = r.isDebug;
        for (let i, x in r.code) { if (!al.dead[i] && x.step is Call or CallAt or CallC) { isCalling = true; break; } }
        if (isCalling) { saved.push(LINK); }
        if (r.isDebug) { saved.push(FRAME); }
        for (let q in cpu.kept) { if (al.used[q] || q == ARM_OWNER && r.isFromC && m.hasSlot) { saved.push(q); } }
        return if ((size + saved.length * 8) % 16 != 0) size + 8 else size;
    }

    // Les registres gardés sont en haut, le premier à l'adresse la plus grande.
    private method eachSaved(top: int, action: (int, int, int) => void) {
        for (var i = 0; i < saved.length; i += 2) {
            if (i + 1 < saved.length) { action(saved[i + 1], saved[i], top - 8 * (i + 2)); } else { action(saved[i], NONE, top - 8 * (i + 1)); }
        }
    }
    private method(int) firstPart() { return if (frame + saved.length * 8 <= MOST_AT_ONCE) frame + saved.length * 8 else (saved.length + 1) / 2 * 16; }

    protected override method settle() {
        note?.saved?.pushAll(saved);
        let whole = frame + saved.length * 8;
        let first = firstPart();
        m.depth = whole;        // LINK est toujours tout en haut
        if (whole == 0) { return; }
        m.addNumber(SP, SP, -first);
        height(first);
        eachSaved(first, (a, b, at) => { if (b == NONE) { m.store(Memory { base: SP, offset: at }, a, 8); } else { m.storeTwo(a, b, SP, at); } });
        if (r.isDebug) { m.addNumber(FRAME, SP, first - 16); }
        if (whole > first) { m.addNumber(SP, SP, first - whole); height(whole); }
        if (r.isFromC && m.hasSlot) { m.findOwner(); }
    }

    private method leave() {
        let whole = frame + saved.length * 8;
        if (isBare || whole == 0) { m.leave(); return; }
        let first = firstPart();
        if (whole > first) { m.addNumber(SP, SP, whole - first); height(first); }
        eachSaved(first, (a, b, at) => { if (b == NONE) { m.load(a, Memory { base: SP, offset: at }, 8); } else { m.loadTwo(a, b, SP, at); } });
        m.addNumber(SP, SP, first);
        height(0);
        m.leave();
        height(whole);
    }

    // --- Instructions ---

    protected override method(int) write(i: int) {
        let x = r.code[i];
        match (x.step) {
            Nothing => {}
            Number => { let to = target(x.to, cpu.spare); m.set(to, x.n); keep(x.to, to); }
            Real => {
                let to = target(x.to, cpu.realSpare);
                let short = shortReal(x.n, x.size);
                if (x.n == 0) { m.clearReal(to); }
                else if (short >= 0) { m.setReal(to, short, x.size); }
                else { m.loadReal(to, Memory { block: reals.number, offset: reals.placeOf(x.n) }, x.size); }
                keepReal(x.to, to);
            }
            Copy => {
                if (r.reals[x.to]) { keepReal(x.to, real(x.a, target(x.to, cpu.realSpare))); }
                else { keep(x.to, whole(x.a, target(x.to, cpu.spare))); }
            }
            Add => calculate(x, (to, a, b) => m.apply(0x8B, to, a, b), (to, a, n) => m.addNumber(to, a, n));
            Subtract => calculate(x, (to, a, b) => m.apply(0xCB, to, a, b), (to, a, n) => m.addNumber(to, a, -n));
            And => calculate(x, (to, a, b) => m.apply(0x8A, to, a, b), (to, a, n) => m.applyNumber(0x92, to, a, n));
            Or => calculate(x, (to, a, b) => m.apply(0xAA, to, a, b), (to, a, n) => m.applyNumber(0xB2, to, a, n));
            Xor => calculate(x, (to, a, b) => m.apply(0xCA, to, a, b), (to, a, n) => m.applyNumber(0xD2, to, a, n));
            Multiply => calculate(x, (to, a, b) => m.multiply(to, a, b), (to, a, n) => multiplyNumber(to, a, n));
            ShiftLeft, ShiftRight, ShiftZero => {
                let kind = match (x.step) { ShiftLeft => 0; ShiftZero => 1; else => 2; };
                calculate(x, (to, a, b) => m.shiftBy(kind, to, a, b), (to, a, n) => m.shift(kind, to, a, n & 63));
            }
            Divide, Modulo, DivideWhole, ModuloWhole => {
                let isSigned = x.step is Divide or Modulo;
                let isRest = x.step is Modulo or ModuloWhole;
                let divide = (to: int, a: int, b: int) => {
                    m.divide(if (isRest) VALUE else to, a, b, isSigned);
                    if (isRest) { m.multiplyLess(to, VALUE, b, a); }
                };
                calculate(x, divide, (to, a, n) => { m.set(TEMP, n); divide(to, a, TEMP); });
            }
            MultiplyHigh => calculate(x, (to, a, b) => m.highPart(to, a, b, false), (to, a, n) => { m.set(TEMP, n); m.highPart(to, a, TEMP, false); });
            MultiplySigned => {
                let to = target(x.to, cpu.spare);
                let a = whole(x.a, cpu.spare);
                m.set(TEMP, x.n);
                m.highPart(to, a, TEMP, true);
                keep(x.to, to);
            }
            Negate => { let to = target(x.to, cpu.spare); m.negate(to, whole(x.a, cpu.spare)); keep(x.to, to); }
            Invert => { let to = target(x.to, cpu.spare); m.invert(to, whole(x.a, cpu.spare)); keep(x.to, to); }
            LowestBit => {
                let to = target(x.to, cpu.spare);
                m.reverseBits(to, whole(x.a, cpu.spare));
                m.countZeros(to, to);
                keep(x.to, to);
            }
            HighestBit => {
                let to = target(x.to, cpu.spare);
                m.countZeros(to, whole(x.a, cpu.spare));
                m.applyNumber(0xD2, to, to, 63);
                keep(x.to, to);
            }
            RealAdd => calculateReal(x, (to, a, b) => m.addReal(to, a, b, x.size));
            RealSubtract => calculateReal(x, (to, a, b) => m.subtractReal(to, a, b, x.size));
            RealMultiply => calculateReal(x, (to, a, b) => m.multiplyReal(to, a, b, x.size));
            RealDivide => calculateReal(x, (to, a, b) => m.divideReal(to, a, b, x.size));
            PairAdd => calculateReal(x, (to, a, b) => m.applyPair(0x4EE08400, to, a, b));
            PairSubtract => calculateReal(x, (to, a, b) => m.applyPair(0x6EE08400, to, a, b));
            PairAnd => calculateReal(x, (to, a, b) => m.applyPair(0x4E201C00, to, a, b));
            PairOr => calculateReal(x, (to, a, b) => m.applyPair(0x4EA01C00, to, a, b));
            PairXor => calculateReal(x, (to, a, b) => m.applyPair(0x6E201C00, to, a, b));
            PairSame => calculateReal(x, (to, a, b) => m.applyPair(0x6E208C00, to, a, b));
            FoundBits => {
                let to = target(x.to, cpu.spare);
                m.narrow(cpu.realSpare, real(x.a, cpu.realSpare));
                m.realToBits(to, cpu.realSpare);
                m.applyNumber(0x92, to, to, 0x1111111111111111);
                keep(x.to, to);
            }
            PairLeft, PairRight => { let to = target(x.to, cpu.realSpare); m.shiftPair(x.step is PairLeft, to, real(x.a, cpu.realSpare), x.n); keepReal(x.to, to); }
            RealNegate => { let to = target(x.to, cpu.realSpare); m.negateReal(to, real(x.a, cpu.realSpare), x.size); keepReal(x.to, to); }
            RealAbsolute => { let to = target(x.to, cpu.realSpare); m.absoluteReal(to, real(x.a, cpu.realSpare), x.size); keepReal(x.to, to); }
            SquareRoot => { let to = target(x.to, cpu.realSpare); m.rootReal(to, real(x.a, cpu.realSpare), x.size); keepReal(x.to, to); }
            Pair => unite(x);
            Half => {
                let to = target(x.to, cpu.spare);
                let a = real(x.a, cpu.realSpare);
                if (x.n == 1) { m.second(to, a); } else { m.realToBits(to, a); }
                keep(x.to, to);
            }
            ToReal => { let to = target(x.to, cpu.realSpare); m.toReal(to, whole(x.a, cpu.spare), x.size); keepReal(x.to, to); }
            ToWhole => { let to = target(x.to, cpu.spare); m.toWhole(to, real(x.a, cpu.realSpare), x.size); keep(x.to, to); }
            Resize => { let to = target(x.to, cpu.realSpare); m.resize(to, real(x.a, cpu.realSpare), x.size); keepReal(x.to, to); }
            BitsToReal => { let to = target(x.to, cpu.realSpare); m.bitsToReal(to, whole(x.a, cpu.spare)); keepReal(x.to, to); }
            RealToBits => { let to = target(x.to, cpu.spare); m.realToBits(to, real(x.a, cpu.realSpare)); keep(x.to, to); }
            Load => {
                let place = placeOf(x);
                if (r.reals[x.to]) { let to = target(x.to, cpu.realSpare); m.loadReal(to, place, x.size); keepReal(x.to, to); return 0; }
                let to = target(x.to, cpu.spare);
                if (x.about is Fresh) { m.address(TEMP, place); m.loadFresh(to, TEMP); } else { m.load(to, place, x.size); }
                keep(x.to, to);
            }
            Store => {
                let place = placeOf(x);
                if (r.reals[x.c]) { m.storeReal(place, real(x.c, cpu.realSpare), x.size); } else { m.store(place, whole(x.c, VALUE), x.size); }
            }
            StoreNumber => {
                let place = placeOf(x);
                if (x.c != 0) { m.set(VALUE, x.c); }
                m.store(place, if (x.c == 0) ZERO else VALUE, x.size);
            }
            AddNumber => {
                let place = m.settled(placeOf(x), abs(x.size));
                m.load(VALUE, place, x.size);
                if (abs(x.c) < 0x1000000) { m.addNumber(VALUE, VALUE, x.c); } else { m.set(cpu.other, x.c); m.apply(0x8B, VALUE, VALUE, cpu.other); }
                m.store(place, VALUE, x.size);
            }
            CountDown => {
                let place = m.settled(placeOf(x), x.size);
                m.load(VALUE, place, x.size);
                m.addNumber(VALUE, VALUE, -1);
                m.store(place, VALUE, x.size);
                m.jumpIfZero(VALUE, true, x.c);
            }
            Exchange => {
                let at = aloneAt(x);
                let value = whole(x.c, cpu.other);
                let again = m.label();
                m.place(again);
                m.loadAlone(VALUE, at, false);
                let isRefused = if (at == TEMP) cpu.spare else TEMP;
                m.storeAlone(isRefused, value, at, false);
                m.jumpIfZero(isRefused, false, again);
                m.fence();
                keep(x.to, VALUE);
            }
            Order => m.fence();
            AddTogether => {
                let at = aloneAt(x);
                let value = whole(x.c, cpu.other);
                let again = m.label();
                m.place(again);
                m.loadAlone(VALUE, at, true);
                m.apply(0x8B, VALUE, VALUE, value);
                let isRefused = if (at == TEMP) cpu.spare else TEMP;
                m.storeAlone(isRefused, VALUE, at, true);
                m.jumpIfZero(isRefused, false, again);
                m.fence();
            }
            Address => { let to = target(x.to, cpu.spare); m.address(to, placeOf(x)); keep(x.to, to); }
            Function => { let to = target(x.to, cpu.spare); m.function(to, x.n); keep(x.to, to); }
            Call => { give(r.lists[x.c], 0, NONE); m.call(x.n, x.size); receiveResult(x); }
            CallAt => {
                m.move(cpu.other, whole(x.a, cpu.other));       // garde l'adresse pendant que les arguments prennent leur place
                give(r.lists[x.c], 0, NONE);
                m.callAt(cpu.other);
                receiveResult(x);
            }
            CallC => {
                m.move(cpu.other, whole(x.a, cpu.other));
                give(r.lists[x.c], x.scale, x.b);
                m.callAt(cpu.other);
                if (x.n > 0) {
                    let place = Memory { base: SP, offset: slotPlaces[x.n - 1] };
                    for (let k in 0..1) { m.store(place with { offset: place.offset + k * 8 }, k, 8); }
                    for (let k in 0..3) { m.storeReal(place with { offset: place.offset + 16 + k * 8 }, k, 8); }
                }
                receiveResult(x);
            }
            System => {
                let all: Transfer[] = [];
                for (let k, v in r.lists[x.c]) { all.push(transfer(cpu.system[k], v)); }
                carry(all, false, cpu.spare);
                m.system();
                keep(x.to, ANSWER);
            }
            MoveBytes => {
                carry([transfer(VALUE, x.a), transfer(cpu.spare, x.b), transfer(cpu.other, x.c)], false, TEMP);
                m.copyBytes(VALUE, cpu.spare, cpu.other);
            }
            FillBytes => {
                carry([transfer(VALUE, x.a), transfer(cpu.spare, x.b), transfer(cpu.other, x.c)], false, TEMP);
                m.fillBytes(VALUE, cpu.spare, cpu.other);
            }
            Label => m.place(x.n);
            Mark => note?.marks?.push(markOf(x));
            Jump => { if (!leadsTo(i + 1, x.n)) { m.jump(x.n); } }
            Branch => return writeBranch(i, x);
            BranchReal => {
                if (leadsTo(i + 1, x.c)) { return 0; }
                let condition = realConditionOf(x.test) ^ x.n;
                compareReals(x);
                if (let label = detour(i, x.c)) { m.jumpIf(condition ^ 1, label); return 1; }
                m.jumpIf(condition, x.c);
            }
            SetIf => {
                compare(x);
                let to = target(x.to, cpu.spare);
                m.setIf(conditionOf(x.test), to);
                keep(x.to, to);
            }
            SetIfReal => {
                compareReals(x);
                let to = target(x.to, cpu.spare);
                m.setIf(realConditionOf(x.test), to);
                keep(x.to, to);
            }
            Return => {
                if (x.n > 0) {
                    let place = Memory { base: SP, offset: slotPlaces[x.n - 1] };
                    for (let k in 0..1) { m.load(k, place with { offset: place.offset + k * 8 }, 8); }
                    for (let k in 0..3) { m.loadReal(k, place with { offset: place.offset + 16 + k * 8 }, 8); }
                }
                if (x.a >= 0) { if (r.reals[x.a]) { m.moveReal(ANSWER, real(x.a, ANSWER)); } else { m.move(ANSWER, whole(x.a, ANSWER)); } }
                leave();
            }
            Stop => m.stop();
        }
        return 0;
    }

    // L'adresse que plusieurs tâches se partagent, seule dans un registre.
    private method(int) aloneAt(x: Ins) {
        let base = whole(x.a, cpu.spare);
        if (x.n == 0) { return base; }
        m.addNumber(TEMP, base, x.n);
        return TEMP;
    }

    // Un calcul entre deux registres, ou entre un registre et le nombre n.
    private method calculate(x: Ins, apply: (int, int, int) => void, applyNumber: (int, int, int) => void) {
        let to = target(x.to, cpu.spare);
        let a = whole(x.a, cpu.spare);
        if (x.b < 0) { applyNumber(to, a, x.n); } else { apply(to, a, whole(x.b, cpu.other)); }
        keep(x.to, to);
    }
    private method calculateReal(x: Ins, apply: (int, int, int) => void) {
        let to = target(x.to, cpu.realSpare);
        let a = real(x.a, cpu.realSpare);
        apply(to, a, real(x.b, cpu.realSpare - 1));
        keepReal(x.to, to);
    }

    private method multiplyNumber(to: int, a: int, n: int) {
        if (n > 0 && (n & n - 1) == 0) { m.shift(0, to, a, n.lowestBit()!); }
        else if (n > 2 && (n - 1 & n - 2) == 0) { m.apply(0x8B, to, a, a, (n - 1).lowestBit()!); }
        else { m.set(TEMP, n); m.multiply(to, a, TEMP); }
    }

    private method unite(x: Ins) {
        let to = cpu.realSpare;
        if (x.a == x.b) {
            let place = target(x.to, to);
            m.twice(place, if (r.reals[x.a]) real(x.a, to) else whole(x.a, cpu.spare), r.reals[x.a]);
            keepReal(x.to, place);
            return;
        }
        if (r.reals[x.a]) { m.moveReal(to, real(x.a, to)); } else { m.bitsToReal(to, whole(x.a, cpu.spare)); }
        m.putSecond(to, if (r.reals[x.b]) real(x.b, to - 1) else whole(x.b, cpu.spare), r.reals[x.b]);
        keepReal(x.to, to);
    }

    // --- Comparaisons ---

    private method compare(x: Ins) {
        let a = whole(x.a, cpu.spare);
        if (x.b < 0) { m.compareNumber(a, x.n); } else { m.compare(a, whole(x.b, cpu.other)); }
    }
    private method compareReals(x: Ins) {
        let a = real(x.a, cpu.realSpare);
        m.compareReal(a, real(x.b, cpu.realSpare - 1), x.size);
    }

    // Un calcul qui saute s'il va trop loin. L'instruction qui suit fait presque toujours ce calcul : il ne se fait alors qu'une fois.
    private method(int) writeSure(i: int, x: Ins) {
        let y = if (i + 1 < r.code.length) r.code[i + 1] else x;
        let isPart = isSameWork(x, y) && !al.dead[i + 1];
        let step = stepOf(x.test);
        if (!isPart && step is Subtract) { compare(x); m.jumpIf(conditionOf(x.test), x.c); return 0; }
        let home = if (isPart) target(y.to, cpu.spare) else cpu.spare;
        let a = whole(x.a, cpu.spare);
        var b = if (x.b >= 0) whole(x.b, cpu.other) else NONE;
        // Le message montrera les deux valeurs : le résultat ne prend la place d'aucune avant le saut.
        let to = if (home == cpu.spare || home != a && home != b && isFreeAt(x, home)) home else if (home != b) cpu.spare else cpu.other;
        if (step is Multiply) {
            if (b == NONE) { b = TEMP; m.set(b, x.n); }
            m.highPart(VALUE, a, b, true);
            m.multiply(to, a, b);
            m.compareHigh(VALUE, to);
        }
        else if (b == NONE) { m.addSureNumber(step is Subtract, to, a, x.n); }
        else { m.addSure(step is Subtract, to, a, b); }
        m.jumpIf(conditionOf(x.test), x.c);
        if (!isPart) { return 0; }
        m.move(home, to);
        keep(y.to, home);
        return 1;
    }

    private method(int) writeBranch(i: int, x: Ins) {
        if (leadsTo(i + 1, x.c)) { return 0; }
        if (isOver(x.test)) { return writeSure(i, x); }
        let other = detour(i, x.c);
        let test = if (other != null) opposite(x.test) else x.test;
        let label = other ?? x.c;
        if (x.b < 0 && x.n == 0 && test is Equal or NotEqual) { m.jumpIfZero(whole(x.a, cpu.spare), test is Equal, label); }
        else if (x.b < 0 && x.n == 0 && test is Less or GreaterEqual) { m.jumpIfNegative(whole(x.a, cpu.spare), test is Less, label); }
        else { compare(x); m.jumpIf(conditionOf(test), label); }
        return if (other != null) 1 else 0;
    }
}
