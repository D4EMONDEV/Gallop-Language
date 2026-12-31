// Traduit les instructions simples d'une fonction en vraies instructions, une fois leurs registres choisis : ce qui est pareil pour tous les
// processeurs. La suite est dans m_select_x64.gp et m_select_arm64.gp.
import m_ir;
import m_loops;
import m_machine;
import m_registers;

// Une valeur à mettre dans un registre, avec d'autres, comme si tout se faisait en même temps.
struct Transfer {
    to: int;
    from: int = -1;             // un registre
    memory: Memory? = null;
    number: int = 0;
}

abstract class Selector {
    let machine: Machine;
    let r: Routine;
    let al: Allocator;
    let cpu: Cpu;
    let blocks: DataBlock[];
    let reals: RealNumbers;
    let note: FunctionNote? = null;         // avec --debug
    protected let slotPlaces: int[] = [];   // où commence chaque emplacement, depuis le haut de la pile
    protected var spillPlace: int = 0;
    protected var aroundPlace: int = 0;     // où un appel rare range les registres qui servent encore
    protected var frame: int = 0;
    protected let saved: int[] = [];

    // Le haut de la pile vient de changer.
    protected method height(size: int) { note?.heights?.push(Height { at: machine.code.length, size: size }); }

    // --- Ce que chaque processeur fait à sa façon ---

    // Choisit les registres à garder sur la pile, dans `saved`, et arrondit la place de cette fonction comme il le faut.
    protected abstract method(int) prepare(size: int);
    protected abstract method settle();
    // Traduit cette instruction ; renvoie le nombre de suivantes déjà traduites avec elle.
    protected abstract method(int) write(i: int);
    // La place que prennent sur la pile les arguments de cet appel d'une fonction du C.
    protected abstract method(int) roomInC(x: Ins);
    // Le calcul que l'on vient d'écrire dit déjà si son résultat est nul ou négatif : inutile de le comparer à 0. Renvoie le nombre
    // d'instructions traduites ainsi, à partir de celle-ci.
    protected method(int) writeSigned(i: int, x: Ins, v: int) { return 0; }
    protected var tested: int = NONE;

    protected method translate() {
        var size = 0;
        for (let x in r.code) {     // les arguments qui n'ont pas trouvé de registre
            if (x.step is CallC) { size = max(size, roomInC(x)); }
            if (!(x.step is Call or CallAt)) { continue; }
            var wholes = 0; var reals = 0;
            for (let v in r.lists[x.c]) { if (r.reals[v]) { reals++; } else { wholes++; } }
            size = max(size, (max(wholes - cpu.given.length, 0) + max(reals - 8, 0)) * 8);
        }
        for (let s in r.slots) { slotPlaces.push(size); size += (s + 7) / 8 * 8; }
        spillPlace = size;
        size += al.spillCount * 8;
        aroundPlace = size;
        size += al.aroundCount * 8;
        frame = prepare(size);
        isBare = canWait();
        if (!isBare) { settle(); }
        receive();
        var i = 0;
        while (i < r.code.length) {
            if (isBare && i == r.entry) { isBare = false; settle(); tested = NONE; }
            if (!al.dead[i]) {
                let before = tested;
                tested = NONE;
                if (before != NONE) {
                    let count = writeSigned(i, r.code[i], before);
                    if (count > 0) { i += count; continue; }
                }
                let kept = al.around[i];
                if (kept != null) {
                    for (let k, q in kept) { if (q >= cpu.split) { machine.storeReal(aroundOf(k), q - cpu.split, 8); } else { machine.store(aroundOf(k), q, 8); } }
                }
                i += write(i);
                if (kept != null) {
                    for (let k, q in kept) { if (q >= cpu.split) { machine.loadReal(q - cpu.split, aroundOf(k), 8); } else { machine.load(q, aroundOf(k), 8); } }
                }
            }
            i++;
        }
    }

    // Le début de la fonction peut-il se passer de la place qu'elle prend d'habitude sur la pile ? Voir splitStart, dans m_optimize.gp.
    protected var isBare: bool = false;
    protected method(bool) canWait() {
        if (r.entry == 0 || frame == 0 && saved.length == 0 || r.isWindows && r.isFromC) { return false; }
        let isFine = (v: int) => v < 0 || homeOf(v) <= NOWHERE || homeOf(v) >= 0 && (r.reals[v] || !cpu.kept.contains(homeOf(v)));
        for (let i in 0..<r.entry) {
            let x = r.code[i];
            if (al.dead[i]) { continue; }
            if (!isFine(x.to) || !isFine(x.a) || !isFine(x.b) || readsThird(x.step) && !isFine(x.c)) { return false; }
        }
        return r.params.all(isFine);
    }

    protected method(Memory) aroundOf(k: int) { return Memory { base: cpu.stack, offset: aroundPlace + k * 8 }; }

    // --- Où est chaque chose ---

    protected method(int) homeOf(v: int) { return if (v >= 0) al.homes[v] else NOWHERE; }
    protected method(Memory) spillOf(home: int) {
        if (home <= WRITTEN) { return Memory { block: reals.number, offset: reals.placeOf(al.written[WRITTEN - home]) }; }
        return Memory { base: cpu.stack, offset: spillPlace + (-1 - home) * 8 };
    }

    // Le registre qui contient v : le sien, ou celui-ci, où l'on vient de la mettre.
    protected method(int) whole(v: int, spare: int) {
        let home = homeOf(v);
        if (home >= 0) { return home; }
        machine.load(spare, spillOf(home), 8);
        return spare;
    }
    protected method(int) sizeIn(v: int) { return if (al.isWide[v]) 16 else 8; }
    protected method(int) real(v: int, spare: int) {
        let home = homeOf(v);
        if (home >= 0) { return home; }
        machine.loadReal(spare, spillOf(home), sizeIn(v));
        return spare;
    }
    protected method(int) target(v: int, spare: int) { return if (homeOf(v) >= 0) homeOf(v) else spare; }
    // Le résultat est dans ce registre : il va en mémoire, si c'est là qu'on l'attend.
    protected method keep(v: int, from: int) {
        let home = homeOf(v);
        if (home >= 0) { machine.move(home, from); } else if (home != NOWHERE) { machine.store(spillOf(home), from, 8); }
    }
    protected method keepReal(v: int, from: int) {
        let home = homeOf(v);
        if (home >= 0) { machine.moveReal(home, from); } else if (home != NOWHERE) { machine.storeReal(spillOf(home), from, sizeIn(v)); }
    }

    // La mémoire que désigne cette instruction. Peut se servir des deux registres jamais donnés.
    protected method(Memory) placeOf(x: Ins) {
        let index = if (x.b >= 0) whole(x.b, cpu.other) else -1;
        if (isBlock(x.a)) { return Memory { block: blockOf(x.a), index: index, scale: x.scale, offset: x.n, isLocal: blocks[blockOf(x.a)].isLocal }; }
        if (isSlot(x.a)) { return Memory { base: cpu.stack, index: index, scale: x.scale, offset: slotPlaces[slotOf(x.a)] + x.n }; }
        return Memory { base: whole(x.a, cpu.spare), index: index, scale: x.scale, offset: x.n };
    }

    // --- Plusieurs valeurs à la fois ---

    protected method(Transfer) transfer(to: int, v: int) {
        let n = r.numbers[v];
        if (n != null) { return Transfer { to: to, number: n }; }
        let home = homeOf(v);
        return if (home >= 0) Transfer { to: to, from: home } else Transfer { to: to, memory: spillOf(home) };
    }

    // `spare` : un registre libre, pour deux valeurs qui échangent leur place.
    protected method carry(all: Transfer[], isReal: bool, spare: int) {
        let left = all.filter(t => t.from >= 0 && t.from != t.to);
        let move = (to: int, from: int) => { if (isReal) { machine.moveReal(to, from); } else { machine.move(to, from); } };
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
            if (let place = t.memory) { if (isReal) { machine.loadReal(t.to, place, 8); } else { machine.load(t.to, place, 8); } }
            else { machine.set(t.to, t.number); }
        }
    }

    protected method receive() {
        let isForWindows = r.isWindows && r.isFromC;
        var stack = frame + saved.length * 8 + cpu.returnRoom + (if (isForWindows) al.windows.length * 8 else 0);
        let wholes: Transfer[] = []; let reals: Transfer[] = [];
        var w = 0; var f = 0;
        for (let k, p in r.params) {    // d'abord ceux qui vont en mémoire
            let home = homeOf(p);
            let isReal = r.reals[p];
            let isAsked = k == 0 && r.isAsked;
            let from = if (isForWindows) (if (k >= al.windows.length) -1 else if (isReal) k else al.windows[k]) else if (isAsked) cpu.asked else if (k >= r.params.length - r.stacked) -1 else if (isReal) (if (f < 8) f else -1) else if (w < cpu.given.length) cpu.given[w] else -1;
            if (isReal) { f++; } else if (!isAsked) { w++; }
            if (from < 0) { stack += 8; }
            if (home == NOWHERE || !al.arrives[k]) { continue; }
            if (from < 0) {
                let place = Memory { base: cpu.stack, offset: stack - 8 };
                if (home < 0) { machine.load(cpu.spare, place, 8); machine.store(spillOf(home), cpu.spare, 8); }
                else if (isReal) { reals.push(Transfer { to: home, memory: place }); }
                else { wholes.push(Transfer { to: home, memory: place }); }
            } else if (home < 0) {
                if (isReal) { machine.storeReal(spillOf(home), from, 8); } else { machine.store(spillOf(home), from, 8); }
            } else if (isReal) { reals.push(Transfer { to: home, from: from }); }
            else { wholes.push(Transfer { to: home, from: from }); }
        }
        carry(wholes, false, cpu.spare);
        carry(reals, true, cpu.realSpare);
    }

    // Met chaque argument là où l'attend la fonction appelée. `code` : le registre qui en contient l'adresse, ou NONE.
    // `stacked` : combien des derniers vont sur la pile dans tous les cas. `asked` : voir Cpu.asked ; ou NONE.
    protected method give(args: int[], stacked: int, asked: int) {
        let wholes: Transfer[] = []; let reals: Transfer[] = [];
        var stack = 0;
        for (let k, v in args) {
            let isReal = r.reals[v];
            let isStacked = k >= args.length - stacked;
            if (isReal && !isStacked && reals.length < 8) { reals.push(transfer(reals.length, v)); }
            else if (!isReal && !isStacked && wholes.length < cpu.given.length) { wholes.push(transfer(cpu.given[wholes.length], v)); }
            else {
                let place = Memory { base: cpu.stack, offset: stack };
                stack += 8;
                if (isReal) { machine.storeReal(place, real(v, cpu.realSpare), 8); }
                else if (let n = r.numbers[v]) { machine.set(cpu.spare, n); machine.store(place, cpu.spare, 8); }
                else { machine.store(place, whole(v, cpu.spare), 8); }
            }
        }
        if (asked != NONE) { wholes.push(transfer(cpu.asked, asked)); }
        carry(wholes, false, cpu.spare);
        carry(reals, true, cpu.realSpare);
    }

    protected method receiveResult(x: Ins) {
        if (x.to < 0) { return; }
        if (r.reals[x.to]) { keepReal(x.to, ANSWER); } else { keep(x.to, ANSWER); }
    }

    // Un repère pour gdb.
    protected method(Mark) markOf(x: Ins) {
        let place = if (x.a == NONE) 0 else if (isSlot(x.a)) slotPlaces[slotOf(x.a)] else spillPlace + (-1 - homeOf(x.a)) * 8;
        return Mark { at: machine.code.length, kind: x.c, value: x.n, place: place, column: x.size };
    }

    // L'étiquette n est-elle juste après ?
    protected method(bool) leadsTo(from: int, n: int) {
        var i = from;
        while (i < r.code.length) {
            if (r.code[i].step is Label) { if (r.code[i].n == n) { return true; } }
            else if (!al.dead[i]) { return false; }
            i++;
        }
        return false;
    }

    // Là où mène ce saut, le programme s'arrête-t-il sans lire ce registre ? Un résultat peut alors y aller avant le saut.
    protected method(bool) isFreeAt(x: Ins, to: int) {
        if (places.length == 0) {
            places = [NONE; r.depths.length];
            for (let i, y in r.code) { if (y.step is Label) { places[y.n] = i; } }
        }
        let made: int[] = [];
        var isFine = true;
        for (let i in places[x.c] + 1..<r.code.length) {
            let y = r.code[i];
            if (y.step is Label or Jump or Return || isBranch(y.step)) { return false; }
            eachRead(r, y, v => { if (v >= 0 && !made.contains(v) && homeOf(v) == to) { isFine = false; } });
            if (!isFine) { return false; }
            if (y.step is Stop) { return true; }
            if (y.to >= 0) { made.push(y.to); }
        }
        return false;
    }
    private var places: int[] = [];

    // Un saut par-dessus un autre saut : le premier devient inutile si l'on inverse le test.
    protected method(int?) detour(i: int, label: int) {
        if (i + 1 >= r.code.length || !(r.code[i + 1].step is Jump) || !leadsTo(i + 2, label)) { return null; }
        return r.code[i + 1].n;
    }
}
