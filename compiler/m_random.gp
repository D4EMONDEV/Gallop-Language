// Éprouve l'étage du bas du générateur de code machine : compiler/m_registers.gp, m_select.gp, m_x64.gp et m_elf.gp.
//
//     gallop run compiler/m_random.gp [nombre de programmes] [graine] [taille des fonctions]
//
// Chaque programme est fait de fonctions tirées au hasard, écrites en instructions simples (compiler/m_ir.gp). Elles sont d'abord suivies
// une à une par un petit interprète, puis traduites, et l'exécutable doit donner les mêmes nombres. L'un de ses deux blocs de données est rangé
// comme ce qui appartient à une tâche.
import m_elf;
import m_ir;
import m_optimize;
import m_registers;
import m_select;
import m_x64;

let FUNCTIONS = 14;         // par programme ; chacune n'appelle que les suivantes
let BUDGET = 3_000_000;     // d'instructions suivies par l'interprète : au-delà, le programme ne sert à rien
let BLOCK_SIZE = 256;
let RESULTS = 3;            // le bloc des résultats ; les données sont dans les blocs 1 et 2

exception TooLong { }

let WHOLES = [Step.Add, Step.Subtract, Step.Multiply, Step.And, Step.Or, Step.Xor];
let SHIFTS = [Step.ShiftLeft, Step.ShiftRight, Step.ShiftZero];
let DIVISIONS = [Step.Divide, Step.Modulo, Step.DivideWhole, Step.ModuloWhole];
let REAL_STEPS = [Step.RealAdd, Step.RealSubtract, Step.RealMultiply, Step.RealDivide];
let TESTS = [Test.Equal, Test.NotEqual, Test.Less, Test.GreaterEqual, Test.LessEqual, Test.Greater, Test.Below, Test.AboveEqual,
    Test.BelowEqual, Test.Above];
let REAL_TESTS = [Test.Equal, Test.NotEqual, Test.Less, Test.GreaterEqual, Test.LessEqual, Test.Greater];
let SIZES = [1, 2, 4, 8, -1, -2, -4];
let ODD = [0, 1, -1, 2, 3, 5, 7, 8, 9, 63, 64, 127, 128, 255, 256, -128, -129, 65535, 0x7FFFFFFF, 0x80000000, -0x80000000, -0x80000001,
    0x123456789ABCDEF, 1 << 63, ~(1 << 63)];

// --- Le hasard ---

private method(T) pick<T>(t: T[]) { return t[random(0..<t.length)]; }

class Writer {
    let all: Routine[];
    let r: Routine;
    let wholes: int[] = [];         // ses variables
    let reals: int[] = [];
    let slots: int[] = [];
    let size: int;                  // le nombre d'étapes à écrire, au plus
    var left: int = 0;

    method(int) someNumber() { return if (random(1..3) == 1) pick(ODD.copy()) else random(-100..100); }

    method(int) whole() {
        if (random(1..5) == 1) { return r.number(someNumber()); }
        return pick(wholes);
    }

    method(int) real() {
        if (random(1..6) == 1) { return r.real(pick([0.0, 1.0, -1.5, 0.1, 1e300, 1e-300, 123456.75]), 8); }
        return pick(reals);
    }

    method(Spot) spot(size: int) {
        let isBlockSpot = random(1..3) == 1;
        let base = if (isBlockSpot) blockBase(random(1..2)) else slotBase(pick(slots));
        let bytes = max(size, -size);
        match (random(1..4)) {
            1 => return Spot { base: base, offset: random(0..64 - bytes) };
            2 => {
                let index = r.applyNumber(Step.And, pick(wholes), 7);
                return Spot { base: base, index: index, scale: pick([1, 2, 4, 8]), offset: random(0..64 - 56 - bytes) };
            }
            3 => return Spot { base: r.address(Spot { base: base, offset: 8 }), offset: random(-8..56 - bytes) };
            else => {
                let index = r.applyNumber(Step.And, pick(wholes), 15);
                let start = r.address(Spot { base: base, offset: 4 });
                return Spot { base: start, index: index, scale: 2, offset: random(-4..20) };
            }
        }
    }

    method setWhole(value: int) { r.copy(pick(wholes), value); }

    method step() {
        left--;
        match (random(1..25)) {
            1, 2, 3, 4, 5 => r.applyTo(pick(wholes), pick(WHOLES.copy()), whole(), whole());
            6 => {
                let count = if (random(1..2) == 1) r.number(random(0..63)) else r.applyNumber(Step.And, pick(wholes), 63);
                r.applyTo(pick(wholes), pick(SHIFTS.copy()), whole(), count);
            }
            7 => {      // un diviseur qui ne vaut ni 0 ni -1
                let by = if (random(1..2) == 1) r.number(pick([2, 3, 7, 10, -5, 1000])) else r.applyNumber(Step.Or, r.applyNumber(Step.And, whole(), 0xFFFFF), 1);
                r.applyTo(pick(wholes), pick(DIVISIONS.copy()), whole(), by);
            }
            8 => setWhole(r.apply(Step.MultiplyHigh, whole(), pick(wholes)));
            9 => setWhole(r.alone(pick([Step.Negate, Step.Invert]), whole()));
            10 => setWhole(r.alone(pick([Step.LowestBit, Step.HighestBit]), r.applyNumber(Step.Or, whole(), pick([1, 64, 4096]))));
            11 => r.copy(pick(reals), r.applyReal(pick(REAL_STEPS.copy()), real(), real(), 8));
            12 => r.copy(pick(reals), r.applyReal(pick(REAL_STEPS.copy()), real(), real(), 8));
            13 => {     // sur 4 octets, puis de nouveau sur 8
                let a = r.aloneReal(Step.Resize, real(), 8); let b = r.aloneReal(Step.Resize, real(), 8);
                let c = r.applyReal(pick(REAL_STEPS.copy()), a, b, 4);
                r.copy(pick(reals), r.aloneReal(Step.Resize, c, 4));
            }
            14 => {
                match (random(1..3)) {
                    1 => r.copy(pick(reals), r.aloneReal(Step.RealNegate, real(), 8));
                    2 => r.copy(pick(reals), r.aloneReal(Step.SquareRoot, real(), 8));
                    else => r.copy(pick(reals), r.aloneReal(Step.ToReal, whole(), 8));
                }
            }
            15 => setWhole(r.wholeOf(real(), 8));
            16 => setWhole(r.setIf(pick(TESTS.copy()), whole(), pick(wholes)));
            17 => setWhole(r.setIfReal(pick(REAL_TESTS.copy()), real(), real(), 8));
            18 => { let size = pick(SIZES.copy()); setWhole(r.load(spot(size), size)); }
            19, 20 => { let size = pick([1, 2, 4, 8]); r.store(spot(size), whole(), size); }
            21 => {
                let size = pick([1, 2, 4, 8]);
                r.addNumber(spot(size), random(-100..100), size);
            }
            22 => {
                let to = r.address(Spot { base: slotBase(pick(slots)) }); let from = r.address(Spot { base: blockBase(random(1..2)) });
                let count = if (random(1..2) == 1) r.number(random(0..64)) else r.applyNumber(Step.And, pick(wholes), 63);
                if (random(1..2) == 1) { r.emit(Ins { step: Step.MoveBytes, a: to, b: from, c: count }); }
                else { r.emit(Ins { step: Step.FillBytes, a: to, b: r.applyNumber(Step.And, whole(), 255), c: count }); }
            }
            23 => {     // d'un seul geste
                let base = if (random(1..2) == 1) blockBase(random(1..2)) else slotBase(pick(slots));
                let at = r.address(Spot { base: base, offset: random(8..48) });
                let n = random(-8..8);
                if (random(1..2) == 1) { r.emit(Ins { step: Step.AddTogether, a: at, n: n, c: pick(wholes) }); return; }
                let to = r.register();
                r.emit(Ins { step: Step.Exchange, to: to, a: at, n: n, c: whole(), size: 4 });
                setWhole(to);
            }
            else => call();
        }
    }

    method call() {
        if (r.id + 1 >= all.length) { return; }
        let other = all[random(r.id + 1..all.length - 1)];
        let args: int[] = [];
        for (let p in other.params) { args.push(if (other.reals[p]) real() else whole()); }
        let isReal = returnsReal(other.id);
        let to = r.register(isReal);
        if (random(1..3) == 1) {
            let code = r.register();
            r.emit(Ins { step: Step.Function, to: code, n: other.id });
            r.callAt(to, code, args);
        } else { r.call(if (random(1..8) == 1) NONE else to, other.id, args); if (r.code.last().to == NONE) { return; } }
        r.copy(pick(if (isReal) reals else wholes), to);
    }

    method branch(label: int) {
        if (random(1..3) == 1) { r.branchReal(pick(REAL_TESTS.copy()), real(), real(), label, 8, random(1..2) == 1); return; }
        r.branch(pick(TESTS.copy()), whole(), pick(wholes), label);
    }

    method block(depth: int) {
        for (let _ in 1..random(1..5)) {
            if (left <= 0) { return; }
            let kind = random(1..9);
            if (kind == 1 && depth < 4) {
                let no = r.label(); let end = r.label();
                branch(no);
                block(depth + 1);
                if (random(1..3) != 1) { r.jump(end); }
                r.place(no);
                block(depth + 1);
                r.place(end);
            } else if (kind == 2 && depth < 3) {
                let count = r.copyOf(r.number(random(1..6)));
                r.depth++;
                let start = r.label(); let end = r.label();
                r.place(start);
                block(depth + 1);
                if (random(1..3) == 1) { branch(end); }
                block(depth + 1);
                r.applyTo(count, Step.Subtract, count, r.number(1));
                r.branch(Test.Greater, count, r.number(0), start);
                r.depth--;
                r.place(end);
            } else if (kind == 3) {         // un détour, écrit après tout le reste
                let far = r.label(); let back = r.label();
                branch(far);
                r.place(back);
                r.away(far, () => {
                    for (let _ in 1..random(1..4)) { step(); }
                    r.jump(back);
                });
            } else if (kind == 5) {         // un saut par-dessus un autre
                let skip = r.label(); let end = r.label();
                branch(skip);
                r.jump(end);
                r.place(skip);
                step();
                r.place(end);
            } else if (kind == 4) {
                let size = pick([4, 8]); let end = r.label();
                let place = Spot { base: if (random(1..2) == 1) blockBase(random(1..2)) else slotBase(pick(slots)), offset: random(0..56) };
                if (random(1..2) == 1) { r.store(place, r.number(1), size); }
                r.countDown(place, size, end);
                step();
                r.place(end);
            } else { for (let _ in 1..random(1..4)) { step(); } }
        }
    }

    // Une fonction peut commencer par une boucle, qui se sert tout de suite de ses paramètres.
    method startWithLoop() {
        let given = r.params.filter(p => !r.reals[p]);
        if (given.length < 2) { return; }
        let count = given[0]; let other = pick(given.slice(1));
        r.depth++;
        let start = r.label();
        r.place(start);
        r.applyTo(count, Step.ShiftZero, count, r.number(random(5..20)));
        r.applyTo(other, pick(WHOLES.copy()), pick(given), count);
        r.branch(Test.NotEqual, count, r.number(0), start);
        r.depth--;
        wholes.push(other);
    }

    method run() {
        if (random(1..3) == 1) { startWithLoop(); }
        for (let p in r.params) { if (random(1..2) == 1) { (if (r.reals[p]) reals else wholes).push(p); } }
        for (let _ in 1..random(2..14)) { wholes.push(r.copyOf(r.number(someNumber()))); }
        for (let _ in 1..random(1..9)) { reals.push(r.copyOf(r.real(double(random(-50..50)) / 4, 8))); }
        for (let _ in 1..random(1..3)) {
            let s = r.slot(64);
            slots.push(s);
            for (let i in 0..<8) { r.store(Spot { base: slotBase(s), offset: i * 8 }, pick(wholes)); }
        }
        left = random(1..size);
        while (left > 0) { block(0); }
        if (returnsReal(r.id)) {
            var sum = reals[0];
            for (let x in reals.slice(1)) { sum = r.applyReal(Step.RealAdd, sum, x, 8); }
            r.leave(sum);
            r.finish();
            return;
        }
        var sum = r.number(17);
        for (let x in wholes) { sum = r.apply(Step.Add, r.applyNumber(Step.Multiply, sum, 31), x); }
        for (let x in reals) { sum = r.apply(Step.Xor, r.applyNumber(Step.Multiply, sum, 33), r.wholeOf(x, 8)); }
        for (let s in slots) { for (let i in 0..<8) { sum = r.apply(Step.Xor, sum, r.load(Spot { base: slotBase(s), offset: i * 8 })); } }
        r.leave(sum);
        r.finish();
    }
}

method(bool) returnsReal(id: int) { return id % 5 == 4; }

// --- L'interprète ---

let CODE = 1 << 40;             // l'« adresse » d'une fonction

class Interpreter {
    let all: Routine[];
    let memory: int[] = [];     // deux blocs de données, puis les emplacements des fonctions en cours
    var spent: int = 0;

    method(double) four(x: double) { return double(float(x)); }

    method(bool) compare(t: Test, a: int, b: int) {
        let low = 1 << 63;
        return match (t) {
            Equal => a == b; NotEqual => a != b; Less => a < b; GreaterEqual => a >= b; LessEqual => a <= b; Greater => a > b;
            Below => (a ^ low) < (b ^ low); AboveEqual => (a ^ low) >= (b ^ low);
            BelowEqual => (a ^ low) <= (b ^ low); Above => (a ^ low) > (b ^ low);
        };
    }
    method(bool) compareReal(t: Test, a: double, b: double) {
        return match (t) {
            Equal => a == b; NotEqual => a != b; Less => a < b; GreaterEqual => a >= b; LessEqual => a <= b; else => a > b;
        };
    }

    method(int) divideWhole(a: int, b: int) {      // sans signe, bit par bit
        var rest = 0; var result = 0;
        for (let i in 63..0 by -1) {
            rest = rest << 1 | (a >> i & 1);
            if (compare(Test.AboveEqual, rest, b)) { rest -= b; result |= 1 << i; }
        }
        return result;
    }
    method(int) high(a: int, b: int) {
        let low = 0xFFFFFFFF;
        let a0 = a & low; let a1 = a >>> 32; let b0 = b & low; let b1 = b >>> 32;
        let middle = a1 * b0 + (a0 * b0 >>> 32);
        let other = a0 * b1 + (middle & low);
        return a1 * b1 + (middle >>> 32) + (other >>> 32);
    }

    // Le résultat de cette fonction va dans l'un de ces deux champs.

    var wholeResult: int = 0;
    var realResult: double = 0.0;

    method run(r: Routine, wholeArgs: int[], realArgs: double[]) {
        let ints = [0; r.reals.length]; let reals = [0.0; r.reals.length];
        var w = 0; var f = 0;
        for (let p in r.params) { if (r.reals[p]) { reals[p] = realArgs[f]; f++; } else { ints[p] = wholeArgs[w]; w++; } }
        let frame = memory.length;
        let places: int[] = [];
        for (let s in r.slots) { places.push(memory.length); memory.pushAll([0; s]); }
        let labels = [0; r.depths.length];
        for (let i, x in r.code) { if (x.step is Label) { labels[x.n] = i; } }
        let base = (a: int) => if (isBlock(a)) (blockOf(a) - 1) * BLOCK_SIZE else if (isSlot(a)) places[slotOf(a)] else ints[a];
        var i = 0;
        while (true) {
            let x = r.code[i];
            i++;
            spent++;
            if (spent > BUDGET) { throw TooLong { }; }
            let b = if (x.b >= 0) ints[x.b] else x.n;
            let a = if (x.a >= 0) ints[x.a] else 0;
            let isWhole = x.a >= 0 && x.b >= 0;
            let at = if (x.step is Load || x.step is Store || x.step is StoreNumber || x.step is AddNumber || x.step is Address || x.step is CountDown)
                base(x.a) + (if (x.b >= 0) ints[x.b] * x.scale else 0) + x.n else 0;
            let p = if (x.a >= 0) reals[x.a] else 0.0; let q = if (x.b >= 0) reals[x.b] else 0.0;
            match (x.step) {
                Nothing, Label => {}
                Number => ints[x.to] = x.n;
                Real => { let bytes: int[] = []; bytes.pushLittleInt(x.n, 8); reals[x.to] = bytes.littleDoubleAt(0, 8); }
                Copy => { if (r.reals[x.to]) { reals[x.to] = p; } else { ints[x.to] = a; } }
                Add => ints[x.to] = a + b;
                Subtract => ints[x.to] = a - b;
                Multiply => ints[x.to] = a * b;
                And => ints[x.to] = a & b;
                Or => ints[x.to] = a | b;
                Xor => ints[x.to] = a ^ b;
                ShiftLeft => ints[x.to] = a << b;
                ShiftRight => ints[x.to] = a >> b;
                ShiftZero => ints[x.to] = a >>> b;
                Divide => ints[x.to] = a / b;
                Modulo => ints[x.to] = a % b;
                DivideWhole => ints[x.to] = divideWhole(a, b);
                ModuloWhole => ints[x.to] = a - divideWhole(a, b) * b;
                MultiplyHigh => ints[x.to] = high(a, b);
                Negate => ints[x.to] = -a;
                Invert => ints[x.to] = ~a;
                LowestBit => ints[x.to] = a.lowestBit()!;
                HighestBit => { var n = 63; while ((a >>> n & 1) == 0) { n--; } ints[x.to] = n; }
                RealAdd => reals[x.to] = if (x.size == 4) four(p + q) else p + q;
                RealSubtract => reals[x.to] = if (x.size == 4) four(p - q) else p - q;
                RealMultiply => reals[x.to] = if (x.size == 4) four(p * q) else p * q;
                RealDivide => reals[x.to] = if (x.size == 4) four(p / q) else p / q;
                RealNegate => reals[x.to] = -p;
                SquareRoot => reals[x.to] = sqrt(p);
                ToReal => reals[x.to] = double(a);
                ToWhole => ints[x.to] = if (p >= -9223372036854775808.0 && p < 9223372036854775808.0) int(p) else 1 << 63;
                Resize => reals[x.to] = if (x.size == 8) four(p) else p;
                Load => {
                    let size = max(x.size, -x.size);
                    let n = memory.littleIntAt(at, size);
                    ints[x.to] = if (x.size < 0) n << 64 - 8 * size >> 64 - 8 * size else n;
                }
                Store => write(at, ints[x.c], x.size);
                StoreNumber => write(at, x.c, x.size);
                AddNumber => write(at, memory.littleIntAt(at, x.size) + x.c, x.size);
                CountDown => {
                    write(at, memory.littleIntAt(at, x.size) - 1, x.size);
                    if (memory.littleIntAt(at, x.size) == 0) { i = labels[x.c]; }
                }
                Address => ints[x.to] = at;
                Function => ints[x.to] = CODE + x.n;
                Call, CallAt => {
                    let ws: int[] = []; let rs: double[] = [];
                    for (let v in r.lists[x.c]) { if (r.reals[v]) { rs.push(reals[v]); } else { ws.push(ints[v]); } }
                    let other = all[if (x.step is Call) x.n else a - CODE];
                    run(other, ws, rs);
                    if (x.to >= 0) { if (returnsReal(other.id)) { reals[x.to] = realResult; } else { ints[x.to] = wholeResult; } }
                }
                Exchange => {
                    ints[x.to] = memory.littleIntAt(a + x.n, 4);
                    write(a + x.n, ints[x.c], 4);
                }
                AddTogether => write(a + x.n, memory.littleIntAt(a + x.n, 8) + ints[x.c], 8);
                MoveBytes => { for (let k in 0..<ints[x.c]) { memory[a + k] = memory[b + k]; } }
                FillBytes => { for (let k in 0..<ints[x.c]) { memory[a + k] = b & 255; } }
                Jump => i = labels[x.n];
                Branch => { if (compare(x.test, a, b)) { i = labels[x.c]; } }
                BranchReal => { if (compareReal(x.test, p, q) != (x.n == 1)) { i = labels[x.c]; } }
                SetIf => ints[x.to] = if (compare(x.test, a, b)) 1 else 0;
                SetIfReal => ints[x.to] = if (compareReal(x.test, p, q)) 1 else 0;
                Return => {
                    if (r.reals[x.a]) { realResult = p; } else { wholeResult = a; }
                    while (memory.length > frame) { memory.pop(); }
                    return;
                }
                else => throw TooLong { };
            }
        }
    }

    method write(at: int, value: int, size: int) { for (let k in 0..<size) { memory[at + k] = value >> 8 * k & 255; } }
}

// --- Un programme ---

struct Trial {
    routines: Routine[];
    calls: int[][];                 // ce que le programme donne à chaque fonction : le rang d'un nombre dans ODD
}

method(Trial) invent(size: int) {
    let all: Routine[] = [];
    for (let id in 0..<FUNCTIONS) {
        let r = Routine { name: "f${id}", id: id };
        for (let _ in 1..random(1..11)) { r.params.push(r.register(random(1..3) == 1)); }
        all.push(r);
    }
    for (let r in all) { Writer { all: all, r: r, size: size }.run(); }
    let calls: int[][] = [];
    for (let r in all) { calls.push(r.params.map(_ => random(0..<ODD.length))); }
    return Trial { routines: all, calls: calls };
}

// Les nombres attendus : le résultat de chaque fonction, puis les données.
method(int[]) expected(t: Trial) {
    let run = Interpreter { all: t.routines };
    run.memory.pushAll([0; BLOCK_SIZE * 2]);
    let results: int[] = [];
    for (let r in t.routines) {
        let wholes: int[] = []; let reals: double[] = [];
        for (let k, p in r.params) { if (r.reals[p]) { reals.push(double(t.calls[r.id][k])); } else { wholes.push(ODD[t.calls[r.id][k]]); } }
        run.run(r, wholes, reals);
        results.pushLittleInt(if (returnsReal(r.id)) (if (run.realResult >= -1e18 && run.realResult <= 1e18) int(run.realResult) else 1 << 63)
            else run.wholeResult, 8);
    }
    results.pushAll(run.memory.slice(0, BLOCK_SIZE * 2));
    return results;
}

// L'exécutable, qui écrit ces nombres. `isFast` : ses fonctions sont d'abord améliorées, ce qui les change.
method(int[]) translate(t: Trial, isFast: bool) {
    let start = Routine { name: "départ", id: FUNCTIONS };
    let blocks = [DataBlock { bytes: [0; 16], isLocal: true }, DataBlock { empty: BLOCK_SIZE }, DataBlock { empty: BLOCK_SIZE, isLocal: true },
        DataBlock { empty: FUNCTIONS * 8 }];
    for (let r in t.routines) {
        let args: int[] = [];
        for (let k, p in r.params) {
            let n = t.calls[r.id][k];
            args.push(if (r.reals[p]) start.real(double(n), 8) else start.number(ODD[n]));
        }
        let to = start.register(returnsReal(r.id));
        start.call(to, r.id, args);
        var value = to;
        if (returnsReal(r.id)) {
            value = start.copyOf(start.number(1 << 63));
            let end = start.label();
            start.branchReal(Test.GreaterEqual, to, start.real(-1e18, 8), end, 8, true);
            start.branchReal(Test.LessEqual, to, start.real(1e18, 8), end, 8, true);
            start.copy(value, start.wholeOf(to, 8));
            start.place(end);
        }
        start.store(Spot { base: blockBase(RESULTS), offset: r.id * 8 }, value);
    }
    for (let part in [RESULTS, 1, 2]) {
        start.emit(Ins {
            step: Step.System, to: NONE,
            c: start.list([start.number(1), start.number(1), start.address(Spot { base: blockBase(part) }),
                start.number(if (part == RESULTS) FUNCTIONS * 8 else BLOCK_SIZE)])
        });
    }
    start.emit(Ins { step: Step.System, to: NONE, c: start.list([start.number(60), start.number(0)]) });
    start.stop();
    let m = Machine { };
    let starts: int[] = [];
    // Une partie de chaque fonction, tirée au hasard, passe pour rarement utile : elle est traduite autrement, avec le même résultat.
    for (let r in t.routines) {
        let ends: int[] = [r.code.length];
        for (let i, x in r.code) { if (x.step is Jump || x.step is Return || x.step is Stop) { ends.push(i + 1); } }
        r.coldAt = ends.pick();
    }
    let all: Routine?[] = [];
    for (let r in t.routines + [start]) { all.push(r); }
    if (isFast) {
        let better = Optimizer { routines: all };
        better.run();
        for (let r in all) { better.finish(r!); }
    }
    for (let r in t.routines + [start]) {
        starts.push(m.code.length);
        let al = Allocator { r: r };
        al.run();
        Selector { m: m, r: r, al: al, blocks: blocks }.run();
    }
    starts.push(m.code.length);
    openLocals(m, 0);
    m.call(FUNCTIONS);
    return executable(m, starts, blocks, FUNCTIONS + 1, null, null);
}

method(int) main(args: string[]) {
    let count = if (args.length > 0) args[0].toInt() ?? 200 else 200;
    let seed = if (args.length > 1) args[1].toInt() ?? 1 else 1;
    let size = if (args.length > 2) args[2].toInt() ?? 60 else 60;
    let folder = createTempFolder()!;
    let exe = "${folder}/essai"; let out = "${folder}/sortie";
    var failures = 0; var skipped = 0; var steps = 0; var bytes = 0;
    for (let i in 0..<count) {
        seedRandom(seed * 1_000_003 + i);
        let t = invent(size);
        var wanted: int[] = [];
        try { wanted = expected(t); } catch (e: TooLong) { skipped++; continue; }
        for (let isFast in [false, true]) {
        let file = translate(t, isFast);
        bytes += file.length;
        for (let r in t.routines) { steps += r.code.length; }
        writeBytes(exe, file);
        makeExecutable(exe);
        let code = runProgram("sh", ["-c", "\"$0\" > \"$1\"", exe, out]);
        let got = readBytes(out) ?? [];
        if (code == 0 && got == wanted) { continue; }
        failures++;
        if (failures > 3) { continue; }
        let all = t.routines.map(r => r.toText());
        var first = 0;
        while (first < min(got.length, wanted.length) && got[first] == wanted[first]) { first++; }
        eprintln("programme ${i} (graine ${seed})${if (isFast) ", amélioré" else ""} : code ${code ?? -1}, ${got.length} octets sur ${wanted.length}, premier écart à ${first} "
            + "(${if (first < FUNCTIONS * 8) "f${first / 8}" else "données"})");
        if (failures == 1) {
            writeBytes("${TRACE}.exe", file);
            writeFile("${TRACE}.txt", all.join("\n"));
            eprintln("  gardé : ${TRACE}.exe et ${TRACE}.txt");
        }
        }
    }
    deleteFile(exe); deleteFile(out); deleteFolder(folder);
    println("${count - skipped} programmes, ${steps} instructions simples, ${bytes} octets ; ${skipped} trop longs ; ${failures} faux");
    return if (failures > 0) 1 else 0;
}

let TRACE = "build/machine";
