// Éprouve l'étape qui ne compte plus les références inutiles : compiler/m_counts.gp.
//
//     gallop run compiler/m_random_counts.gp [nombre de fonctions] [graine]
//
// Chaque fonction est écrite en instructions simples (compiler/m_ir.gp) : des références prises et rendues, comme le fait un vrai programme, puis
// une ou deux instructions abîmées au hasard. Un petit interprète la suit avant et après l'étape, avec le même hasard. Tout ce qui peut voir un
// compteur doit y lire le même nombre, et les mêmes objets doivent disparaître au même moment.
import m_counts;
import m_ir;

let OBJECTS = 4;
let WILD = 0;               // les fonctions que l'on appelle : l'une peut tout changer,
let READER = 1;             // l'autre ne fait que lire,
let QUIET = 2;              // la dernière ne touche à aucun compteur
let MOST_STEPS = 1500;

private method(T) pick<T>(t: T[]) { return t[random(0..<t.length)]; }
private method(bool) chance(percent: int) { return random(0..99) < percent; }

class Writer {
    let r: Routine = Routine { name: "essai", id: 3 };
    private let refs: int[] = [];
    private var whole: int = 0;         // un nombre dont personne ne sait rien
    private var serial: int = 0;
    private let exits: int[] = [];      // où sortent les boucles autour
    private let tops: int[] = [];

    method(Routine) run() {
        for (let _ in 0..<random(1..4)) { refs.push(r.register()); }
        whole = r.register();
        for (let v in refs) { load(v); }
        r.emit(Ins { step: Step.Load, to: whole, a: blockBase(1), n: next() });
        block(0);
        r.leave(whole);
        r.finish();
        if (chance(60)) { for (let _ in 0..<random(1..2)) { spoil(); } }
        return r;
    }

    // Chaque instruction qui compte a son numéro : on la reconnaît après l'étape.
    private method(int) next() { serial += 8; return serial; }
    private method load(v: int) { r.emit(Ins { step: Step.Load, to: v, a: blockBase(1), n: next(), about: About.Link }); }

    private method block(depth: int) { for (let _ in 0..<random(1..3)) { one(depth); } }

    private method one(depth: int) {
        let v = pick(refs);
        match (random(1..(if (depth < 4) 18 else 8))) {
            1 => look(v);
            2 => r.emit(Ins { step: Step.Load, to: whole, a: blockBase(1), n: next() });
            3 => { if (chance(50)) { load(v); } }
            4 => { if (chance(40)) { r.copy(v, pick(refs)); } }
            5 => { if (chance(30)) { r.emit(Ins { step: Step.Number, to: v }); } }
            6 => { if (chance(40)) { r.call(whole, pick([WILD, READER, QUIET, QUIET]), [next()]); } }
            7 => { if (chance(20)) { r.emit(Ins { step: Step.Load, to: whole, a: v, n: 0, size: 4, about: pick([About.Count, About.Any]) }); } }
            8 => { if (exits.length > 0 && chance(50)) { ask(pick([exits.last(), tops.last()])); } }
            9, 10, 11, 12 => hold(v, depth);
            13 => {             // si
                let end = r.label();
                ask(end);
                block(depth + 1);
                r.place(end);
            }
            14 => {             // si, sinon
                let other = r.label(); let end = r.label();
                ask(other);
                block(depth + 1);
                r.jump(end);
                r.place(other);
                block(depth + 1);
                r.place(end);
            }
            15 => {             // une boucle
                let top = r.label(); let end = r.label();
                tops.push(top); exits.push(end);
                r.place(top);
                if (chance(50)) { ask(end); }
                block(depth + 1);
                ask(top);
                r.place(end);
                tops.pop(); exits.pop();
            }
            16 => keep(depth);
            17 => {             // let autre = v;
                let other = pick(refs);
                r.copy(other, v);
                if (chance(50)) { take(other, true); block(depth + 1); give(if (chance(80)) other else v, true); }
            }
            else => chain(depth);
        }
    }

    private method look(v: int) {
        let end = r.label();
        let isMaybe = chance(60);
        if (isMaybe) { r.branchNumber(Test.Equal, v, 0, end); }
        if (chance(70)) { r.emit(Ins { step: Step.Load, to: whole, a: v, n: 16, about: About.Field }); }
        else { r.emit(Ins { step: Step.Store, a: v, n: 16, c: whole, about: About.Field }); }
        if (isMaybe) { r.place(end); }
    }

    // Un test sur ce que l'on ne connaît pas, ou sur null ; parfois vers l'arrêt du programme.
    private method ask(label: int) {
        if (chance(10)) {
            let stop = r.label();
            r.branchNumber(Test.Below, whole, 100, stop);
            let v = if (chance(20)) pick(refs) else NONE;
            r.away(stop, () => {            // plus personne n'y regarde de compteur, mais un objet peut encore y être rendu
                r.call(NONE, QUIET, [next()]);
                if (v != NONE) {
                    let last = r.label();
                    r.countDown(Spot { base: v, about: About.Count }, 4, last);
                    r.stop();
                    r.place(last);
                }
                r.stop();
            });
        }
        if (chance(20)) { r.branchNumber(pick([Test.Equal, Test.NotEqual]), pick(refs), 0, label); }
        else { r.branchNumber(pick([Test.Less, Test.GreaterEqual]), whole, 500, label); }
    }

    private method take(v: int, isMaybe: bool) {
        let end = r.label();
        if (isMaybe) { r.branchNumber(Test.Equal, v, 0, end); }
        r.addNumber(Spot { base: v, about: About.Count }, 1, 4);
        if (isMaybe) { r.place(end); }
    }
    private method give(v: int, isMaybe: bool) {
        let end = r.label(); let last = r.label();
        if (isMaybe) { r.branchNumber(Test.Equal, v, 0, end); }
        r.countDown(Spot { base: v, about: About.Count }, 4, last);
        r.away(last, () => { r.call(NONE, WILD, [v]); r.jump(end); });
        r.place(end);
    }

    private method hold(v: int, depth: int) {
        let isMaybe = chance(50);
        take(v, isMaybe);
        block(depth + 1);
        give(v, isMaybe || chance(20));
    }

    // p = q ; while (p != null) { ... p = p.suivant; }
    private method chain(depth: int) {
        let p = pick(refs); let next = pick(refs); let old = pick(refs);
        let top = r.label(); let end = r.label();
        take(p, true);
        r.place(top);
        r.branchNumber(Test.Equal, p, 0, end);
        look(p);
        block(depth + 1);
        load(next);
        take(next, true);
        r.copy(old, p);
        r.copy(p, next);
        give(old, true);
        if (chance(70)) { r.jump(top); } else { r.branchNumber(Test.NotEqual, p, 0, top); }
        r.place(end);
        give(p, true);
    }

    // for (let p in t) { if (...) { grand = p; } }
    private method keep(depth: int) {
        let best = pick(refs); let p = pick(refs); let old = pick(refs);
        let top = r.label(); let end = r.label(); let next = r.label();
        let isMaybe = chance(50);
        take(best, isMaybe);
        r.place(top);
        load(p);
        take(p, isMaybe);
        if (chance(40)) { block(depth + 1); }
        ask(next);
        take(p, isMaybe);
        r.copy(old, best);
        r.copy(best, p);
        give(old, true);
        r.place(next);
        give(p, isMaybe);
        ask(top);
        r.place(end);
        give(best, true);
    }

    // Une erreur dans la fonction : la règle « chacun rend ce qu'il a pris » n'est plus sûre.
    private method spoil() {
        let at = random(0..<r.code.length);
        let x = r.code[at];
        match (random(1..5)) {
            1 => { if (!isPlace(x)) { r.code[at] = Ins { step: Step.Nothing }; } }
            2 => { if (!isPlace(x) && x.a >= 0 && refs.contains(x.a)) { r.code[at].a = pick(refs); } }
            3 => {
                let labels = r.code.filter(y => y.step is Label).map(y => y.n);
                if (x.step is Branch) { r.code[at].c = pick(labels); } else if (x.step is Jump) { r.code[at].n = pick(labels); }
            }
            4 => {              // la même, ailleurs
                if (isPlace(x) || x.step is Branch or CountDown && at >= r.coldAt) { return; }
                let to = random(0..<r.coldAt);
                r.code.insert(to, x);
                r.coldAt++;
            }
            else => { if (x.step is Copy && refs.contains(x.to)) { r.code[at].to = pick(refs); } }
        }
    }
    private method(bool) isPlace(x: Ins) { return x.step is Label or Jump or Return or Stop; }
}

exception Broken { why: string; }     // cette fonction lit un objet disparu, ou null : ce qu'elle fait ensuite n'a pas de sens

// Suit une fonction. `seen` : tout ce que l'on peut en voir.
class Runner {
    let r: Routine;
    let seen: string[] = [];
    var isCut: bool = false;    // arrêtée avant la fin
    private var luck: int = 0;
    private let values: int[] = [];
    private let counts: int[] = [];
    private let isOwned: bool[] = [];       // le reste du programme tient aussi l'objet

    private method(int) draw(limit: int) {
        luck = wrap(luck * 6364136223846793005 + 1442695040888963407);
        return (luck >>> 33) % limit;
    }

    method run(seed: int) {
        luck = seed;
        values.pushAll([0; r.reals.length]);
        for (let _ in 0..<OBJECTS) { counts.push(1); isOwned.push(true); }
        let places: int[int] = [];
        for (let i, x in r.code) { if (x.step is Label) { places[x.n] = i; } }
        var i = 0;
        for (let _ in 0..<MOST_STEPS) {
            let x = r.code[i];
            i++;
            match (x.step) {
                Nothing, Label => {}
                Number => { values[x.to] = x.n; }
                Copy => { values[x.to] = values[x.a]; }
                Load => load(x);
                Store => { living(x.a); seen.push("change ${values[x.a]} ${values[x.c]}"); }
                AddNumber => { counts[living(x.a)]++; }
                CountDown => {
                    let k = living(x.a);
                    counts[k]--;
                    if (counts[k] == 0) { seen.push("disparaît ${k}"); i = places[x.c]!; }
                }
                Call => {
                    if (x.n == WILD) { rest(); }
                    seen.push("appelle ${x.n}");
                    if (x.to >= 0) { values[x.to] = draw(1000); }
                }
                Jump => { i = places[x.n]!; }
                Branch => { if (isSo(x)) { i = places[x.c]!; } }
                Return => { rest(); return; }
                Stop => { seen.push("arrêt"); return; }
                else => throw Broken { why: "instruction inattendue" };
            }
        }
        isCut = true;
    }

    // Le rang de l'objet de ce registre.
    private method(int) living(v: int) {
        let k = values[v] - 1;
        if (k < 0 || k >= OBJECTS || counts[k] <= 0) { throw Broken { why: "plus personne dans r${v}" }; }
        return k;
    }

    private method load(x: Ins) {
        if (x.about is Link) { values[x.to] = if (draw(4) == 0) 0 else 1 + draw(OBJECTS); if (values[x.to] > 0 && counts[values[x.to] - 1] <= 0) { values[x.to] = 0; } }
        else if (isBlock(x.a)) { values[x.to] = draw(1000); }
        else {
            let k = living(x.a);
            if (x.n == 0) { seen.push("compteur ${k} : ${counts[k]}"); }
            values[x.to] = draw(1000);
        }
        if (isBlock(x.a)) { seen.push("lit ${x.n}"); } else { seen.push("regarde ${values[x.a]}"); }
    }

    // Tout le reste du programme : il voit les compteurs, et peut lâcher un objet.
    private method rest() {
        seen.push("compteurs ${counts}");
        let k = draw(OBJECTS * 2);
        if (k >= OBJECTS || !isOwned[k] || counts[k] <= 0) { return; }
        isOwned[k] = false;
        counts[k]--;
        if (counts[k] == 0) { seen.push("disparaît ${k}"); }
    }

    private method(bool) isSo(x: Ins) {
        let n = values[x.a];
        return match (x.test) { Equal => n == x.n; NotEqual => n != x.n; Less, Below => n < x.n; else => n >= x.n; };
    }
}

private method(int) countsIn(r: Routine) { return r.code.filter(x => x.step is CountDown or AddNumber).length; }

method(int) main(args: string[]) {
    let count = (if (args.length > 0) args[0].toInt() else null) ?? 20_000;
    let first = (if (args.length > 1) args[1].toInt() else null) ?? 1;
    var better = 0; var removed = 0; var runs = 0; var wrong = 0;
    for (let seed in first..<first + count) {
        seedRandom(seed);
        let r = Writer { }.run();
        let before = Routine { name: "avant", id: 3 };
        before.reals.pushAll(r.reals); before.lists.pushAll(r.lists);
        before.code = r.code.copy();
        before.coldAt = r.coldAt;
        let old = countsIn(r);
        if (!Holder { r: r, isReader: [false, true, false, false], isQuiet: [false, false, true, false] }.run()) { continue; }
        better++;
        removed += old - countsIn(r);
        for (let k in 1..12) {
            let plain = Runner { r: before };
            try { plain.run(seed * 100 + k); } catch (e: Broken) { continue; }
            runs++;
            let quick = Runner { r: r };
            var fault = "";
            try { quick.run(seed * 100 + k); } catch (e: Broken) { fault = e.why; }
            let isCut = plain.isCut || quick.isCut;
            if (plain.isCut && quick.seen.length >= plain.seen.length) { fault = ""; }      // plus rapide, elle est allée plus loin
            let length = if (isCut) min(plain.seen.length, quick.seen.length) else max(plain.seen.length, quick.seen.length);
            if (fault == "" && length <= min(plain.seen.length, quick.seen.length) && plain.seen.slice(0, length) == quick.seen.slice(0, length)) { continue; }
            wrong++;
            if (wrong <= 2) { println("graine ${seed} ${fault}\n${before.toText()}\n--- après\n${r.toText()}\n${plain.seen}\n${quick.seen}"); }
            break;
        }
    }
    println("${count} fonctions au hasard, ${better} améliorées, ${removed} comptes en moins, ${runs} essais : ${wrong} différences");
    return if (wrong == 0) 0 else 1;
}
