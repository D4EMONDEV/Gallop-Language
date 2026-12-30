// Éprouve l'étape qui retire les vérifications inutiles : compiler/m_ranges.gp.
//
//     gallop run compiler/m_random_ranges.gp [nombre de programmes] [graine]
//
// Chaque programme est fait de quelques fonctions tirées au hasard, écrites en instructions simples (compiler/m_ir.gp) : des calculs, vérifiés ou
// non, des tests, des boucles de toutes les formes, et des appels, même d'une fonction par elle-même. Un petit interprète les suit, et note entre
// quels nombres sont restés les deux côtés de chaque vérification. L'étape doit avoir prévu au moins cela, et n'en retirer aucune qui a servi.
//
// Les nombres sont souvent au bord : là où un calcul commence à dépasser, et là où un test change de réponse. Les règles d'un seul calcul sont
// d'abord éprouvées à part, sur des étendues au hasard.
import m_ir;
import m_layout;
import m_ranges;

let FUNCTIONS = 5;
let MOST_STEPS = 3000;      // un programme sans fin s'arrête là : ce qu'il a déjà fait compte quand même
let DEEPEST = 40;
let RULES = 60;             // de calculs seuls par programme
let CONSTANTS = 1;          // le bloc d'un tableau constant
let ITEMS = 7;

exception Enough { }        // le programme s'arrête là, pour une raison ou une autre

let WHOLES = [Step.Add, Step.Subtract, Step.Multiply, Step.Add, Step.Subtract, Step.Multiply, Step.And, Step.Or, Step.Xor, Step.ShiftLeft, Step.ShiftRight,
    Step.ShiftZero, Step.Divide, Step.Modulo, Step.DivideWhole, Step.ModuloWhole];
let TESTS = [Test.Equal, Test.NotEqual, Test.Less, Test.GreaterEqual, Test.LessEqual, Test.Greater, Test.Less, Test.GreaterEqual, Test.Below, Test.AboveEqual,
    Test.BelowEqual, Test.Above];
let OVERS = [Test.AddOver, Test.SubOver, Test.MulOver];

private method(T) pick<T>(t: T[]) { return t[random(0..<t.length)]; }
private method(bool) chance(percent: int) { return random(0..99) < percent; }
private method(bool) isShift(s: Step) { return s is ShiftLeft or ShiftRight or ShiftZero; }
private method(bool) isChecked(s: Step) { return s is Add or Subtract or Multiply; }

private method(int) someNumber() {
    let kind = random(1..20);
    if (kind <= 11) { return random(-12..12); }
    if (kind <= 13) { return random(-300..300); }
    if (kind == 14) { return wrap(random(1..0x7FFFFFFFFFFFFFFF) * pick([1, -1])); }
    return wrap((1 << random(0..63)) * pick([1, 1, -1]) + random(-2..2));
}

// --- Un programme au hasard ---

class Writer {
    let r: Routine;
    let params: int[];                  // le nombre de paramètres de chaque fonction
    private let vars: int[] = [];       // remplies à plusieurs endroits
    private let once: int[] = [];       // à un seul
    private let exits: int[] = [];      // où sortent les boucles autour
    private let tops: int[] = [];
    private var left: int = 0;

    method run() {
        for (let _ in 0..<params[r.id]) { let p = r.register(); r.params.push(p); (if (chance(50)) vars else once).push(p); }
        for (let _ in 0..<random(1..4)) { vars.push(r.copyOf(r.number(someNumber()))); }
        left = random(4..26);
        while (left > 0) { block(0); }
        r.leave(value());
        r.finish();
    }

    private method(int) value() {
        if (chance(12)) { return r.number(someNumber()); }
        return if (once.length > 0 && chance(45)) pick(once) else pick(vars);
    }
    private method(int) target() {
        if (chance(55)) { return pick(vars); }
        return r.register();
    }
    // Un registre rempli une seule fois se lit dans la suite du même bloc.
    private method keep(to: int) { if (!vars.contains(to)) { once.push(to); } }

    private method block(depth: int) {
        let known = once.length;
        for (let _ in 1..random(1..5)) {
            if (left <= 0) { break; }
            left--;
            statement(depth);
            if (chance(45)) { probe(); }
        }
        while (once.length > known && depth > 0) { once.pop(); }
    }

    // Une vérification qui ne sert qu'à noter ces nombres.
    private method probe() {
        let far = failure();
        if (chance(50)) { r.emit(Ins { step: Step.Branch, test: pick(OVERS.copy()), a: value(), n: someNumber(), c: far }); }
        else if (chance(80)) { r.emit(Ins { step: Step.Branch, test: pick(OVERS.copy()), a: value(), b: value(), c: far }); }
        else { r.emit(Ins { step: Step.Branch, test: Test.AboveEqual, a: value(), n: random(1..30), c: far }); }
    }
    // Là où s'arrête le programme, parfois en appelant l'une des fonctions.
    private method(int) failure() {
        let far = r.label();
        let to = random(1..<FUNCTIONS);
        let args = if (chance(12)) given(to) else null;
        r.away(far, () => { if (args != null) { r.call(NONE, to, args); } r.stop(); });
        return far;
    }
    private method(int[]) given(to: int) { return [0; params[to]].map(_ => value()); }

    private method compute() {
        let step = pick(WHOLES.copy());
        let a = value();
        let b = if (chance(50)) NONE else value();
        let n = if (isShift(step)) random(0..63) else if (chance(70)) someNumber() else random(1..9);
        if (isShift(step) && b != NONE) { r.emit(Ins { step: step, to: keepIn(), a: a, b: r.applyNumber(Step.And, b, 63) }); return; }
        if (isChecked(step) && chance(65)) {
            let isSwapped = b != NONE && !(step is Subtract) && chance(20);
            r.emit(Ins { step: Step.Branch, test: overTest(step), a: if (isSwapped) b else a, b: if (isSwapped) a else b, n: if (b == NONE) n else 0, c: failure() });
        }
        r.emit(Ins { step: step, to: keepIn(), a: a, b: b, n: if (b == NONE) n else 0 });
    }
    private method(int) keepIn() { let to = target(); keep(to); return to; }

    private method statement(depth: int) {
        let kind = random(1..100);
        if (kind <= 34) { compute(); }
        else if (kind <= 38) { let a = value(); r.emit(Ins { step: pick([Step.Negate, Step.Invert, Step.Copy, Step.LowestBit, Step.HighestBit]), to: keepIn(), a: a }); }
        else if (kind <= 41) { let a = value(); r.emit(Ins { step: Step.SetIf, test: pick(TESTS.copy()), to: keepIn(), a: a, n: someNumber() }); }
        else if (kind <= 48) { read(); }
        else if (kind <= 58) { guard(failure()); }
        else if (kind <= 63) {
            let to = random(1..<FUNCTIONS);
            let args = given(to);
            if (chance(12)) { let code = r.function(to); r.callAt(keepIn(), code, args); } else { r.call(keepIn(), to, args); }
        }
        else if (kind <= 66 && depth > 0) {
            if (tops.length > 0 && chance(70)) { guard(pick(if (chance(50)) exits else tops)); }
            else { let end = r.label(); guard(end); r.leave(value()); r.place(end); }
        }
        else if (depth > 3) { compute(); }
        else if (kind <= 80) {
            let no = r.label(); let end = r.label();
            guard(no);
            if (chance(60)) { probe(); }
            block(depth + 1);
            if (chance(50)) { r.jump(end); r.place(no); if (chance(60)) { probe(); } block(depth + 1); r.place(end); } else { r.place(no); r.place(end); }
        }
        else { loop(depth); }
    }
    private method guard(to: int) {
        let a = value();
        if (chance(50)) { r.emit(Ins { step: Step.Branch, test: pick(TESTS.copy()), a: a, b: value(), c: to }); }
        else { r.emit(Ins { step: Step.Branch, test: pick(TESTS.copy()), a: a, n: someNumber(), c: to }); }
    }

    private method read() {
        let a = value();
        match (random(1..4)) {
            1 => r.emit(Ins { step: Step.Load, to: keepIn(), a: a, n: LIST_LENGTH, size: 8, about: About.Head });
            2 => r.emit(Ins { step: Step.Load, to: keepIn(), a: blockBase(CONSTANTS), n: 8 * random(0..<ITEMS), size: pick([8, 8, 4, -4, 1, -1]) });
            3 => {
                let i = r.applyNumber(Step.ModuloWhole, a, ITEMS);
                r.emit(Ins { step: Step.Load, to: keepIn(), a: blockBase(CONSTANTS), b: i, scale: 8, size: pick([8, 8, 2, -2]) });
            }
            else => r.emit(Ins { step: Step.Load, to: keepIn(), a: a, size: pick([1, 2, 4, 8, -1, -2, -4]) });
        }
    }

    // Les boucles d'un vrai programme (voir writeForRange, dans m_statements.gp), et d'autres, parfois fausses d'un rien.
    private method loop(depth: int) {
        let top = r.label(); let next = r.label(); let end = r.label();
        let i = r.copyOf(value());
        let kind = random(1..6);
        let last = if (chance(60)) r.copyOf(value()) else r.number(someNumber());
        let by = if (kind == 1 || chance(70)) 1 else pick([-1, 2, -2, 4, -4, 5, 16, 1 << 40, 1 << 59, -(1 << 58)]);
        var limit = last;
        match (kind) {
            1 => {
                if (chance(90)) { r.emit(Ins { step: Step.Branch, test: if (chance(90)) Test.Greater else Test.GreaterEqual, a: i, b: last, c: end }); }
                limit = r.applyNumber(Step.Add, last, if (chance(93)) 1 else 2);
            }
            2, 3 => r.emit(Ins { step: Step.Branch, test: Test.GreaterEqual, a: i, b: last, c: end });
            else => {}
        }
        r.place(top);
        if (kind == 4) { r.emit(Ins { step: Step.Branch, test: if (by < 0) Test.LessEqual else Test.GreaterEqual, a: i, b: last, c: end }); }
        let known = once.length; let changing = vars.length;
        once.push(i);
        if (chance(10)) { vars.push(i); }               // le corps peut la changer
        if (chance(15) && r.numbers[last] == null) { vars.push(last); }
        if (chance(70)) { probe(); }
        exits.push(end); tops.push(next);
        block(depth + 1);
        exits.pop(); tops.pop();
        while (vars.length > changing) { vars.pop(); }
        r.place(next);
        if (chance(30)) { r.emit(Ins { step: Step.Branch, test: Test.AddOver, a: i, n: by, c: failure() }); }
        r.emit(Ins { step: Step.Add, to: i, a: i, n: by });
        match (kind) {
            1 => r.emit(Ins { step: Step.Branch, test: Test.NotEqual, a: i, b: if (chance(15)) r.applyNumber(Step.Add, last, 1) else limit, c: top });
            2 => r.emit(Ins { step: Step.Branch, test: Test.Less, a: i, b: last, c: top });
            3 => r.emit(Ins { step: Step.Branch, test: pick(TESTS.copy()), a: i, n: someNumber(), c: top });
            else => r.jump(top);
        }
        while (once.length > known) { once.pop(); }
        r.place(end);
    }
}

// --- Le suivre pas à pas ---

private method(bool) isLower(a: int, b: int) { return (a ^ 1 << 63) < (b ^ 1 << 63); }     // sans regarder le signe
private method(int) divideWhole(a: int, b: int) {
    if (b < 0) { return if (isLower(a, b)) 0 else 1; }
    if (a >= 0) { return a / b; }
    let half = (a >>> 1) / b << 1;
    return if (isLower(wrap(a - half * b), b)) half else half + 1;
}
// Le résultat de ce calcul, ou null s'il ne se fait jamais ainsi.
private method(int?) answer(step: Step, a: int, b: int) {
    match (step) {
        Add => return wrap(a + b);
        Subtract => return wrap(a - b);
        Multiply => return wrap(a * b);
        And => return a & b;
        Or => return a | b;
        Xor => return a ^ b;
        ShiftLeft => return a << b;
        ShiftRight => return a >> b;
        ShiftZero => return a >>> b;
        Divide => return if (b == 0 || b == -1) null else a / b;
        Modulo => return if (b == 0 || b == -1) null else a % b;
        DivideWhole => return if (b == 0) null else divideWhole(a, b);
        ModuloWhole => return if (b == 0) null else wrap(a - divideWhole(a, b) * b);
        Negate => return wrap(-a);
        Invert => return ~a;
        Copy => return a;
        LowestBit, HighestBit => {
            if (a == 0) { return null; }
            if (step is LowestBit) { return a.lowestBit(); }
            var n = 63;
            while ((a >>> n & 1) == 0) { n--; }
            return n;
        }
        else => return null;
    }
}

// Ce que l'on a vu passer à une vérification.
struct Passed {
    a: Extent;
    b: Extent;
    hasStopped: bool;           // elle a servi
}

class Follower {
    let routines: Routine[];
    let blocks: DataBlock[];
    let passed: Passed[int] = [];
    private var steps: int = 0;

    method start() { steps = 0; run(0, [], 0); }

    private method(int) run(id: int, args: int[], depth: int) {
        if (depth > DEEPEST) { throw Enough { }; }
        let r = routines[id];
        let regs = [0x5555_5555; r.reals.length];
        for (let k, p in r.params) { regs[p] = args[k]; }
        let places = [0; r.depths.length];
        for (let i, x in r.code) { if (x.step is Label) { places[x.n] = i; } }
        var i = 0;
        while (true) {
            steps++;
            if (steps > MOST_STEPS) { throw Enough { }; }
            let x = r.code[i];
            i++;
            let a = if (x.a >= 0) regs[x.a] else 0;
            let b = if (x.b >= 0) regs[x.b] else x.n;
            match (x.step) {
                Label, Nothing => {}
                Number => { regs[x.to] = x.n; }
                Jump => { i = places[x.n]; }
                Return => return a;
                Stop => throw Enough { };
                Function => { regs[x.to] = x.n; }
                Load => { regs[x.to] = read(x, b); }
                Call, CallAt => {
                    let got = run(if (x.step is Call) x.n else a, r.lists[x.c].map(v => regs[v]), depth + 1);
                    if (x.to >= 0) { regs[x.to] = got; }
                }
                SetIf => { regs[x.to] = if (isSo(x.test, a, b)) 1 else 0; }
                Branch => {
                    let isTrue = isSo(x.test, a, b);
                    let key = id << 32 | i - 1;
                    let one = Extent { low: a, high: a }; let other = Extent { low: b, high: b };
                    let old = passed[key] ?? Passed { a: one, b: other, hasStopped: false };
                    passed[key] = Passed { a: old.a.joined(one), b: old.b.joined(other), hasStopped: old.hasStopped || isTrue };
                    if (isTrue) { i = places[x.c]; }
                }
                else => { regs[x.to] = answer(x.step, a, b) ?? throw Enough { }; }
            }
        }
    }

    // La mémoire n'existe pas : tout nombre de cette taille peut s'y trouver.
    private method(int) read(x: Ins, index: int) {
        if (isBlock(x.a)) { return blocks[blockOf(x.a)].numberAt(if (x.b >= 0) index * x.scale + x.n else x.n, x.size)!; }
        if (x.about is Head) { return pick([0, 1, random(0..30), random(0..30), 1 << 40, 1 << 47]); }
        if (x.size == 8) { return someNumber(); }
        let bits = 8 * abs(x.size);
        let n = pick([0, 1, -1, 1 << bits - 1, (1 << bits - 1) - 1, random(0..<1 << bits), random(0..20)]);
        return if (x.size > 0) n & (1 << bits) - 1 else n << 64 - bits >> 64 - bits;
    }
}

private method(bool) holds(all: Extent, part: Extent) { return all.low <= part.low && part.high <= all.high; }

// --- Les règles d'un seul calcul ---

private method(Extent) someExtent() {
    let a = someNumber();
    let b = if (chance(20)) a else if (chance(40)) wrap(a + random(0..40)) else someNumber();
    return Extent { low: min(a, b), high: max(a, b) };
}
private method(int) member(e: Extent) {
    return match (random(1..4)) { 1 => e.low; 2 => e.high; 3 => min(max(someNumber(), e.low), e.high); else => min(max(wrap(e.low + random(0..40)), e.low), e.high); };
}
private method(int) tryRules(count: int) {
    var wrong = 0;
    let steps = WHOLES + [Step.Negate, Step.Invert];
    for (let _ in 1..count) {
        let step = pick(steps);
        let a = someExtent(); var b = someExtent();
        if (isShift(step)) { let n = random(0..63); let m = random(0..63); b = if (chance(60)) Extent { low: n, high: n } else Extent { low: min(n, m), high: max(n, m) }; }
        let isSure = isChecked(step) && chance(50);
        let e = extentOf(step, a, b, isSure);
        for (let _ in 1..4) {
            let x = member(a); let y = member(b);
            let isFar = isChecked(step) && isTooFar(step, x, y);
            if (isFar && isUseless(overTest(step), a, b)) { wrong++; println("  ${step} ${x} ${y} dépasse, et ${a} avec ${b} ne le dit pas"); }
            if (isSo(Test.AboveEqual, x, y) && isUseless(Test.AboveEqual, a, b)) { wrong++; println("  ${x} dépasse ${y}, et ${a} avec ${b} ne le dit pas"); }
            if (isSure && isFar) { continue; }
            let n = answer(step, x, y) ?? continue;
            if (n < e.low || n > e.high) { wrong++; println("  ${step} ${x} ${y} donne ${n}, et ${a} avec ${b} annonce ${e}"); }
        }
    }
    return wrong;
}

method(int) main(args: string[]) {
    let count = if (args.length > 0) args[0].toInt() ?? 1000 else 1000;
    let seed = if (args.length > 1) args[1].toInt() ?? 1 else 1;
    var wrong = 0; var checks = 0; var removed = 0; var known = 0; var served = 0;
    for (let k in seed..<seed + count) {
        seedRandom(k);
        wrong += tryRules(RULES);
        let params = [0; FUNCTIONS].map(_ => random(1..3));
        params[0] = 0;
        let routines = params.map(_ => Routine { name: "essai", id: 0 });
        for (let i in 0..<FUNCTIONS) {
            routines[i] = Routine { name: "essai ${i}", id: i };
            Writer { r: routines[i], params: params }.run();
        }
        let items: int[] = [];
        for (let _ in 1..ITEMS) { items.pushLittleInt(if (chance(70)) random(-9..9) else someNumber(), 8); }
        let blocks = [DataBlock { }, DataBlock { bytes: items, isConstant: true }];
        let follower = Follower { routines: routines, blocks: blocks };
        for (let _ in 1..4) { try { follower.start(); } catch (e: Enough) { } }
        let before = routines.map(r => r.code.copy());
        let all: Routine?[] = [];
        for (let r in routines) { all.push(r); }
        let ranger = Ranger { routines: all, blocks: blocks, isOpen: [false; FUNCTIONS] };
        ranger.run();
        for (let d in ranger.doubts) {
            checks++;
            let a = ranger.seen(d.a); let b = ranger.seen(d.b);
            let isGone = routines[d.view].code[d.at].step is Nothing;
            if (isGone) { removed++; }
            if (a.low > 1 << 63 || a.high < ~(1 << 63)) { known++; }
            let p = follower.passed[d.view << 32 | d.at] ?? continue;
            if (p.hasStopped) { served++; }
            let isWrong = !holds(a, p.a) || !holds(b, p.b) || isGone && p.hasStopped;
            if (!isWrong) { continue; }
            wrong++;
            if (wrong <= 3) {
                println("graine ${k}, fonction ${d.view}, instruction ${d.at} : ${p.a} et ${p.b}, mais ${a} et ${b} prévus${if (isGone) ", et retirée" else ""}");
                routines[d.view].code = before[d.view];
                if (args.length > 2) { for (let r in routines) { println(r.toText()); } }
            }
        }
    }
    println("limites : ${count} programmes, ${checks} vérifications, dont ${known} aux limites connues, ${removed} retirées et ${served} qui ont servi ; ${wrong} faux");
    return if (wrong == 0) 0 else 1;
}
