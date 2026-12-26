// Rend plus rapides les fonctions déjà traduites en instructions simples, avant qu'elles ne reçoivent de vrais registres.
//
// 1. Une petite fonction est recopiée à la place de son appel : il n'y a plus d'appel, et ses paramètres deviennent souvent des nombres connus.
// 2. Ce que l'on connaît d'avance est calculé tout de suite : un nombre, une copie, l'adresse d'un champ, un test. Ce qui n'est alors jamais atteint disparaît.
// 3. Une division par un nombre connu devient une multiplication, bien plus rapide.
// 4. Une boucle vérifie à la fin de chaque tour si elle continue, et non au début : un saut de moins.
// 5. Ce qui sert rarement, comme agrandir un tableau ou annoncer une erreur, est mis à l'écart, à la fin de la fonction : le reste garde ses registres.
// 6. Une fonction qui finit par s'appeler elle-même recommence à son début. Une petite qui s'appelle plusieurs fois fait ces appels sur place.
// 7. Une fonction qui répond souvent dès ses premières lignes ne range rien avant de savoir s'il faut aller plus loin.
//
// Un registre « fixe » est rempli à un seul endroit de la fonction. Sa valeur est alors la même partout où on le lit.
import m_ir;
import m_loops;
import m_registers;

private let SMALL = 14;             // au plus, pour une fonction recopiée à chaque appel
private let SMALL_IN_LOOP = 30;     // de même, quand l'appel est dans une boucle
private let ONCE = 120;             // et si elle n'est appelée qu'à cet endroit
private let TOTAL = 60;             // avec ce qu'elle garde à l'écart
private let TOO_LONG = 4000;
private let ITSELF = 1000;          // la longueur d'une fonction recopiée en elle-même, fois le nombre de ses appels
private let TURNS = 1000;           // combien de fois une fonction recommence avant de s'appeler vraiment
// Les méthodes du moteur qui servent rarement : les appels qui y mènent sont mis à l'écart, et ne gênent plus le reste.
private let RARE = ["takeSlowly", "giveSlowly", "passHandful", "growText", "growList", "destroy", "panic", "farCase", "openRoom",
    "runDestructor", "wait"];
private let LEAST = -0x80000000;
private let MOST = 0x7FFFFFFF;

class Optimizer {
    let routines: Routine?[];           // chaque fonction, par son numéro
    private let isRare: bool[] = [];
    let isOnce: bool[] = [];            // appelée à un seul endroit, et connue de personne d'autre
    private let states: int[] = [];     // 0 : à faire, 1 : en cours, 2 : faite
    private let isReader: bool[] = [];  // elle calcule et lit, mais ne change rien
    private let costs: int[] = [];      // le nombre d'instructions qui servent d'habitude ; 0 : à ne pas recopier

    // Celle que l'on améliore.
    private var r: Routine = Routine { name: "", id: NONE };
    private var count: int[] = [];      // combien d'instructions remplissent chaque registre
    private var origin: int[] = [];     // celle qui remplit un registre fixe, ou -1
    private var reads: int[] = [];      // combien d'instructions lisent chaque registre
    private var same: int[] = [];       // le registre dont celui-ci est une copie, ou lui-même
    private var code: Ins[] = [];
    private var isChanged: bool = false;

    method run() {
        states.pushAll([0; routines.length]);
        costs.pushAll([0; routines.length]);
        isReader.pushAll([false; routines.length]);
        for (let f in routines) { isRare.push(f != null && RARE.contains(f.name)); }
        findOnce();
        for (let i in 0..<routines.length) { improve(i); }
    }

    private method findOnce() {
        let calls = [0; routines.length];
        for (let f in routines) {
            if (f == null) { continue; }
            for (let x in f.code) {
                if (x.step is Call) { calls[x.n]++; } else if (x.step is Function) { calls[x.n] += 2; }
            }
        }
        for (let n in calls) { isOnce.push(n == 1); }
    }

    private method improve(id: int) {
        let f = routines[id];
        if (f == null || states[id] != 0) { return; }
        states[id] = 1;
        for (let x in f.code) { if (x.step is Call) { improve(x.n); } }     // ce que l'on recopie est déjà amélioré
        r = f;
        setAside();
        expand();
        simplify();
        if (Splitter { r: f }.run()) { simplify(); }
        if (startAgain(id, f)) { simplify(); } else { unroll(id, f); }
        isReader[id] = !f.code.any(x => !(x.step is Call && x.n == id) && changes(x));
        costs[id] = costOf(f);
        states[id] = 2;
    }

    // Cette instruction change-t-elle autre chose que ce que la fonction garde pour elle ? Un appel qui ne change rien ne se fait pas deux fois.
    private method(bool) changes(x: Ins) {
        return match (x.step) {
            Call => !isReader[x.n];
            Store, StoreNumber, AddNumber, CountDown => !isSlot(x.a);
            CallAt, CallC, System, MoveBytes, FillBytes, Exchange, AddTogether => true;
            Load => x.about is Fresh;
            else => false;
        };
    }

    // Les dernières retouches : elles ne valent rien dans une fonction que l'on recopie encore.
    method finish(f: Routine) {
        r = f;
        lower();
        simplify();
        turnLoops();
        reuse();
        if (Mover { r: f, isReader: isReader }.run()) { reuse(); }
        Keeper { r: f, isReader: isReader }.run();
        clean();
        for (let s, isUsed in usedSlots(f)) { if (!isUsed) { f.slots[s] = 0; } }       // ce qui est maintenant dans des registres
        dropLabels();
        splitStart();
    }
    private method(bool[]) usedSlots(f: Routine) {
        let used = [false; f.slots.length];
        for (let x in f.code) {
            if (isSlot(x.a)) { used[slotOf(x.a)] = true; }
            if ((x.step is CallC || x.step is Return) && x.n > 0) { used[x.n - 1] = true; }
        }
        return used;
    }
    private method reuse() {
        let better = Reuser { r: r, isReader: isReader };
        better.run();
        if (better.hasJump) { clean(); }
    }

    // --- Recopier les petites fonctions ---

    private method(int) costOf(f: Routine) {
        if (f.stacked > 0) { return 0; }
        var cost = 1; var total = 0;
        for (let i, x in f.code) {
            let one = match (x.step) { Nothing, Label, Number, Copy, Jump => 0; Call, CallAt, System => 3; CallC => 1000; Divide, Modulo => 2; else => 1; };
            if (x.step is Return && x.n > 0) { return 0; }
            if (i < f.coldAt) { cost += one; }
            total += one;
        }
        return if (total > TOTAL + cost) 0 else cost;
    }

    private method(bool) isWorth(call: Ins, depth: int, length: int) {
        let id = call.n;
        let cost = if (states[id] == 2) costs[id] else 0;
        if (cost == 0 || depth < 0) { return false; }
        if (length > TOO_LONG) { return cost <= 4; }
        let known = r.lists[call.c].filter(v => r.numbers[v] != null).length;       // un nombre connu la rendra plus courte
        return cost - known * 6 <= (if (isOnce[id]) ONCE else if (depth > 0) SMALL_IN_LOOP else SMALL);
    }

    // Met à l'écart ce qui se termine toujours par un appel rare.
    private method setAside() {
        if (!r.code.any(x => x.step is Call && isRare[x.n])) { return; }
        code = r.code;
        let main: Ins[] = []; let cold: Ins[] = [];
        let limit = min(r.coldAt, code.length);
        var depth = 0;
        var i = 0;
        var isFirst = true;
        while (i < limit) {
            while (i < limit && code[i].step is Label) { depth = r.depths[code[i].n]; main.push(code[i]); i++; isFirst = false; }
            var end = i;
            var hasRare = false;
            while (end < limit && !(code[end].step is Label)) {
                let x = code[end];
                if (x.step is Call && isRare[x.n]) { hasRare = true; }
                end++;
                if (ends(x.step) || x.step is Branch || x.step is BranchReal || x.step is CountDown) { break; }
            }
            if (hasRare && !isFirst && depth >= 0) {
                r.depths.push(-1);
                main.push(Ins { step: Step.Jump, n: r.depths.length - 1 });
                cold.push(Ins { step: Step.Label, n: r.depths.length - 1 });
                for (let k in i..<end) { cold.push(code[k]); }
                if (!ends(cold.last().step)) {
                    r.depths.push(depth);
                    cold.push(Ins { step: Step.Jump, n: r.depths.length - 1 });
                    main.push(Ins { step: Step.Label, n: r.depths.length - 1 });
                }
            } else { for (let k in i..<end) { main.push(code[k]); } }
            isFirst = false;
            i = end;
        }
        for (let k in limit..<code.length) { cold.push(code[k]); }
        r.setCode(main, cold);
    }

    // Une petite fonction qui s'appelle elle-même est recopiée en elle-même : elle s'appelle alors bien moins souvent.
    private method unroll(id: int, f: Routine) {
        let cost = costOf(f);
        if (cost == 0 || cost > SMALL + 4 || !f.code.any(x => x.step is Call && x.n == id)) { return; }
        let first = f with { code: f.code.copy(), reals: f.reals.copy(), numbers: f.numbers.copy(), slots: f.slots.copy(),
            depths: f.depths.copy(), lists: f.lists.map(l => l.copy()) };
        for (let _ in 1..4) {
            if (f.coldAt * f.code.filter(x => x.step is Call && x.n == id).length > ITSELF) { return; }
            let main: Ins[] = []; let cold: Ins[] = [];
            for (let i, x in f.code) {
                if (x.step is Call && x.n == id && i < f.coldAt) { include(x, first, 0, main, cold); }
                else if (i < f.coldAt) { main.push(x); } else { cold.push(x); }
            }
            f.setCode(main, cold);
            simplify();
        }
    }

    // `return somme(n - 1, total + n);` : la fonction n'a plus rien à faire après cet appel, alors elle recommence à son début avec ces valeurs-là.
    // `return 1 + longueur(n.suite);` aussi : elle garde de côté ce qu'il faudra ajouter. Mais pas entre nombres à virgule, où l'ordre des
    // additions change le résultat. Si elle fait encore d'autres appels à elle-même, comme `fib`, il n'y a rien à y gagner.
    // Une récursion sans fin doit toujours s'arrêter avec son message : de temps en temps, l'appel se fait vraiment, et la pile se remplit.
    private method(bool) startAgain(id: int, f: Routine) {
        if (usedSlots(f).any(u => u) || f.stacked > 0) { return false; }
        code = f.code;
        labels = [-1; f.depths.length];
        for (let i, x in code) { if (x.step is Label) { labels[x.n] = i; } }
        let rests: Ins[]?[] = [null; code.length];
        var hasLast = false; var hasRest = false;
        for (let i, x in code) {
            if (!(x.step is Call) || x.n != id) { continue; }
            let rest = if (i < f.coldAt) afterCall(f, i) else null;
            if (rest == null) { return false; }
            rests[i] = rest;
            hasLast = true;
            if (rest.length > 0) { hasRest = true; }
        }
        if (!hasLast) { return false; }
        // Seul ce qui mène à l'un de ces appels fait partie de la boucle.
        let isInside = [false; code.length + 1];
        var isMore = true;
        while (isMore) {
            isMore = false;
            for (let i in code.length - 1..0 by -1) {
                let x = code[i];
                let isIn = rests[i] != null || !ends(x.step) && isInside[i + 1] || x.step is Jump && isInside[labels[x.n]]
                    || (x.step is Branch || x.step is BranchReal || x.step is CountDown) && isInside[labels[x.c]];
                if (isIn != isInside[i]) { isInside[i] = isIn; isMore = true; }
            }
        }
        for (let l, at in labels) { if (at >= 0 && isInside[at] && f.depths[l] >= 0) { f.depths[l]++; } }
        f.depths.push(1);
        let start = f.depths.length - 1;
        let turns = f.register();
        let sum = if (hasRest) f.register() else NONE;
        let main = [Ins { step: Step.Number, to: turns, n: TURNS }]; let cold: Ins[] = [];
        if (hasRest) { main.push(Ins { step: Step.Number, to: sum, n: 0 }); }
        main.push(Ins { step: Step.Label, n: start });
        for (let i, x in code) {
            let out = if (i < f.coldAt) main else cold;
            let rest = rests[i];
            if (rest == null) {
                if (hasRest && x.step is Return) {
                    let all = f.register();
                    out.push(Ins { step: Step.Add, to: all, a: x.a, b: sum });
                    out.push(Ins { step: Step.Return, a: all });
                } else { out.push(x); }
                continue;
            }
            for (let y in rest) { if (y.step is Number) { out.push(y); } }
            f.depths.push(-1);
            let real = f.depths.length - 1;
            out.push(Ins { step: Step.Subtract, to: turns, a: turns, n: 1 });
            out.push(Ins { step: Step.Branch, a: turns, n: 0, c: real, test: Test.Equal });
            cold.push(Ins { step: Step.Label, n: real });
            var result = if (x.to >= 0) f.register(f.reals[x.to]) else NONE;
            cold.push(x with { to: result });
            let add = (y: Ins) => {
                let all = f.register();
                cold.push(y with { to: all, a: result });
                result = all;
            };
            for (let y in rest) {
                if (y.step is Number) { continue; }
                add(y);
                out.push(y with { to: sum, a: sum });
            }
            if (hasRest) { add(Ins { step: Step.Add, b: sum }); }
            cold.push(Ins { step: Step.Return, a: result });
            // Toutes les valeurs sont prêtes avant de changer la première.
            let news = f.lists[x.c].map(v => f.register(f.reals[v]));
            for (let k, v in f.lists[x.c]) { out.push(Ins { step: Step.Copy, to: news[k], a: v }); }
            for (let k, p in f.params) { out.push(Ins { step: Step.Copy, to: p, a: news[k] }); }
            out.push(Ins { step: Step.Jump, n: start });
        }
        f.setCode(main, cold);
        return true;
    }

    // Les additions qui suivent cet appel, s'il ne reste ensuite qu'à renvoyer le résultat ; sinon null. a : le résultat de l'appel, ou ce que l'on en a fait.
    private method(Ins[]?) afterCall(f: Routine, from: int) {
        var value = code[from].to;
        let all: Ins[] = [];
        // Les additions vont se faire avant l'appel : rien de ce qu'elles ajoutent ne peut dépendre de lui. Un nombre rangé après lui est recopié avant.
        let late = [value];
        let numbers: Ins[int] = [];
        var at = from + 1;
        for (let _ in 1..30) {
            if (at >= code.length) { return null; }
            let x = code[at];
            at++;
            match (x.step) {
                Nothing, Label => {}
                Number => {
                    if (x.to == value) { return null; }
                    numbers[x.to] = x;
                }
                Jump => { at = labels[x.n]; }
                Copy => {
                    if (x.a != value || value < 0) { return null; }
                    value = x.to;
                    late.push(value);
                    numbers.remove(value);
                }
                Add => {
                    if (x.scale != 1 || x.a < 0 || x.a != value && x.b != value) { return null; }
                    let other = if (x.a == value) x.b else x.a;
                    if (late.contains(other)) { return null; }
                    let number = numbers[other];
                    if (number != null) {
                        let ready = f.register();
                        all.push(number with { to: ready });
                        all.push(x with { a: value, b: ready });
                    } else { all.push(if (x.a == value) x else x with { a: value, b: other }); }
                    value = x.to;
                    late.push(value);
                    numbers.remove(value);
                }
                Return => { return if (x.n == 0 && x.a == value) all else null; }
                else => { return null; }
            }
        }
        return null;
    }

    private method expand() {
        var hasSmall = false;
        for (let x in r.code) { if (x.step is Call && states[x.n] == 2 && costs[x.n] > 0) { hasSmall = true; break; } }
        if (!hasSmall) { return; }
        var depth = 0;
        let main: Ins[] = []; let cold: Ins[] = [];
        for (let i, x in r.code) {
            if (x.step is Label) { depth = r.depths[x.n]; }
            if (x.step is Call && i < r.coldAt && isWorth(x, depth, main.length)) { include(x, routines[x.n]!, depth, main, cold); }
            else if (i < r.coldAt) { main.push(x); } else { cold.push(x); }
        }
        r.setCode(main, cold);
    }

    // Recopie f à la place de cet appel. Ses registres, ses étiquettes et ses emplacements s'ajoutent à ceux de la fonction.
    private method include(call: Ins, f: Routine, depth: int, main: Ins[], cold: Ins[]) {
        let first = r.reals.length;
        r.reals.pushAll(f.reals);
        r.numbers.pushAll(f.numbers);
        let firstSlot = r.slots.length;
        r.slots.pushAll(f.slots);
        let firstLabel = r.depths.length;
        for (let d in f.depths) { r.depths.push(if (d < 0) -1 else d + depth); }
        let firstList = r.lists.length;
        for (let l in f.lists) { r.lists.push(l.map(v => v + first)); }
        r.depths.push(depth);
        let end = r.depths.length - 1;
        let args = r.lists[call.c];
        for (let k, p in f.params) { main.push(Ins { step: Step.Copy, to: p + first, a: args[k] }); }
        for (let i, x in f.code) {
            let into = if (i < f.coldAt) main else cold;
            var y = x;
            if (y.to >= 0) { y.to += first; }
            if (y.a >= 0) { y.a += first; } else if (isSlot(y.a)) { y.a = slotBase(slotOf(y.a) + firstSlot); }
            if (y.b >= 0) { y.b += first; }
            if (readsThird(x.step)) { y.c += first; } else if (hasList(x.step)) { y.c += firstList; }
            match (x.step) {
                Label, Jump => { y.n += firstLabel; }
                Branch, BranchReal, CountDown => { y.c += firstLabel; }
                Return => {
                    if (call.to >= 0 && y.a >= 0) { into.push(Ins { step: Step.Copy, to: call.to, a: y.a }); }
                    y = Ins { step: Step.Jump, n: end };
                }
                else => {}
            }
            into.push(y);
        }
        main.push(Ins { step: Step.Label, n: end });
    }

    // --- Ce que l'on connaît d'avance ---

    private method simplify() {
        for (let _ in 1..6) {
            isChanged = false;
            survey();
            for (let i in 0..<r.code.length) { r.code[i] = simpler(r.code[i], i); }
            clean();
            if (!isChanged) { break; }
        }
    }

    private method survey() {
        code = r.code;
        let total = r.reals.length;
        count = [0; total];
        origin = [-1; total];
        same = [0; total];
        for (let v in 0..<total) { same[v] = v; }
        reads = [0; total];
        for (let p in r.params) { count[p]++; }
        for (let i, x in code) {
            if (x.to >= 0) { count[x.to]++; origin[x.to] = i; }
            if (x.a >= 0) { reads[x.a]++; }
            if (x.b >= 0) { reads[x.b]++; }
            if (readsThird(x.step)) { reads[x.c]++; }
            if (hasList(x.step)) { for (let v in r.lists[x.c]) { reads[v]++; } }
        }
        for (let v in 0..<total) { if (count[v] != 1) { origin[v] = -1; } }
    }

    private method(bool) isFixed(v: int) { return v < 0 || count[v] == 1; }
    private method(int?) numberIn(v: int) { return if (v >= 0) r.numbers[v] else null; }
    // De même, si une instruction peut le contenir.
    private method(int?) smallIn(v: int) {
        let n = numberIn(v);
        return if (n != null && fits(n)) n else null;
    }
    private method(bool) fits(n: int) { return n >= LEAST && n <= MOST; }

    private method(Ins) simpler(old: Ins, i: int) {
        var x = old;
        if (x.a >= 0) { x.a = same[x.a]; }
        if (x.b >= 0) { x.b = same[x.b]; }
        if (readsThird(x.step)) { x.c = same[x.c]; }
        if (hasList(x.step)) {
            let list = r.lists[x.c];
            for (let k in 0..<list.length) { list[k] = same[list[k]]; }
            return x;
        }
        match (x.step) {
            Copy => {
                let n = numberIn(x.a);
                if (n != null) { return known(x, n); }
                if (x.to == x.a) { return Ins { step: Step.Nothing }; }
                if (isFixed(x.to) && isFixed(x.a)) { same[x.to] = x.a; return x; }
                // Calculé juste avant, et pour cette copie seulement : il va directement à sa place.
                if (x.a == old.a && x.a >= 0 && i > 0 && r.code[i - 1].to == x.a && count[x.a] == 1 && reads[x.a] == 1 && r.reals[x.a] == r.reals[x.to]) {
                    r.code[i - 1].to = x.to;
                    origin[x.a] = -1;
                    count[x.a] = 0;
                    isChanged = true;
                    return Ins { step: Step.Nothing };
                }
            }
            Add, Subtract, Multiply, And, Or, Xor, ShiftLeft, ShiftRight, ShiftZero, Divide, Modulo => { return calculated(x); }
            Negate => { if (let n = numberIn(x.a)) { return known(x, -n); } }
            Invert => { if (let n = numberIn(x.a)) { return known(x, ~n); } }
            Load, Store, StoreNumber, AddNumber => { x = placed(x, true); }
            Address => {
                x = placed(x, true);
                if (x.b == NONE && x.n == 0 && x.a >= 0 && x.a == x.to) { return Ins { step: Step.Nothing }; }
                if (x.b == NONE && x.a >= 0) {
                    if (x.n == 0) { isChanged = true; return simpler(Ins { step: Step.Copy, to: x.to, a: x.a }, i); }
                    isChanged = true;
                    return Ins { step: Step.Add, to: x.to, a: x.a, n: x.n };
                }
            }
            CountDown => { x = placed(x, false); }
            SetIf => { x = compared(x); }
            Branch => { x = tested(compared(x), i); }
            else => {}
        }
        if (x.step is Store) {
            let n = smallIn(x.c);
            if (n != null && !r.reals[x.c]) { isChanged = true; x.step = Step.StoreNumber; x.c = n; }
        }
        return x;
    }

    // Cette instruction donne toujours ce nombre.
    private method(Ins) known(x: Ins, n: int) {
        isChanged = true;
        if (count[x.to] == 1) { r.numbers[x.to] = n; }
        return Ins { step: Step.Number, to: x.to, n: n };
    }
    private method(Ins) copied(x: Ins, from: int) {
        isChanged = true;
        return if (x.to == from) Ins { step: Step.Nothing } else Ins { step: Step.Copy, to: x.to, a: from };
    }

    private method(Ins) calculated(old: Ins) {
        var x = old;
        let isEither = x.step is Add || x.step is Multiply || x.step is And || x.step is Or || x.step is Xor;
        if (x.b >= 0 && isEither && numberIn(x.a) != null && numberIn(x.b) == null) {
            let a = x.a;
            x.a = x.b;
            x.b = a;
        }
        let a = numberIn(x.a);
        let b = if (x.b >= 0) numberIn(x.b) else x.n;
        if (a != null && b != null) {
            let n = resultOf(x.step, a, b);
            if (n != null) { return known(x, n); }
        }
        if (b == null) { return x; }
        if (x.b >= 0 && fits(b)) { isChanged = true; x.b = NONE; x.n = b; }
        if (x.b >= 0) { return x; }
        let n = x.n;
        match (x.step) {
            Add, Subtract, Or, Xor, ShiftLeft, ShiftRight, ShiftZero => { if (n == 0) { return copied(x, x.a); } }
            Multiply => { if (n == 1) { return copied(x, x.a); } if (n == 0) { return known(x, 0); } }
            And => { if (n == -1) { return copied(x, x.a); } if (n == 0) { return known(x, 0); } }
            else => {}
        }
        // (u + 3) + 4
        let from = origin[x.a];
        if (from < 0 || !(x.step is Add || x.step is Subtract)) { return x; }
        let before = code[from];
        if (before.step is Add && before.b == NONE && isFixed(before.a)) {
            let all = before.n + (if (x.step is Add) n else -n);
            if (fits(all) && fits(-all)) { isChanged = true; return Ins { step: Step.Add, to: x.to, a: before.a, n: all }; }
        }
        return x;
    }

    private method(int?) resultOf(step: Step, a: int, b: int) {
        return match (step) {
            Add => a + b; Subtract => a - b; Multiply => a * b; And => a & b; Or => a | b; Xor => a ^ b;
            ShiftLeft => a << (b & 63); ShiftRight => a >> (b & 63); ShiftZero => a >>> (b & 63);
            Divide => if (b == 0 || b == -1) null else a / b;
            Modulo => if (b == 0 || b == -1) null else a % b;
            else => null;
        };
    }

    // La mémoire que désigne cette instruction, à partir de ce dont son adresse est faite.
    private method(Ins) placed(old: Ins, canIndex: bool) {
        var x = old;
        for (let _ in 1..8) {
            if (x.b >= 0) {
                let n = numberIn(x.b);
                if (n != null && fits(n) && fits(x.n + n * x.scale)) { x.n += n * x.scale; x.b = NONE; x.scale = 1; isChanged = true; continue; }
                let from = origin[x.b];
                if (from >= 0) {
                    let y = code[from];
                    if (y.step is Add && y.b == NONE && isFixed(y.a) && fits(x.n + y.n * x.scale)) { x.n += y.n * x.scale; x.b = y.a; isChanged = true; continue; }
                    if (y.step is ShiftLeft && y.b == NONE && isFixed(y.a) && y.n > 0 && y.n <= 3 && x.scale << y.n <= 8) {
                        x.b = y.a; x.scale <<= y.n; isChanged = true; continue;
                    }
                }
            }
            if (x.a < 0) { return x; }
            let from = origin[x.a];
            if (from < 0) { return x; }
            let y = code[from];
            if (y.step is Add && y.b == NONE && isFixed(y.a) && fits(x.n + y.n)) { x.a = y.a; x.n += y.n; isChanged = true; continue; }
            if (y.step is Add && y.b >= 0 && x.b == NONE && canIndex && isFixed(y.a) && isFixed(y.b)) {
                x.a = y.a; x.b = y.b; x.scale = 1; isChanged = true; continue;
            }
            if (y.step is Address && fits(x.n + y.n) && isFixed(y.a) && isFixed(y.b) && (y.b == NONE || x.b == NONE && canIndex)) {
                x.a = y.a; x.n += y.n;
                if (y.b != NONE) { x.b = y.b; x.scale = y.scale; }
                isChanged = true; continue;
            }
            return x;
        }
        return x;
    }

    private method(Ins) compared(old: Ins) {
        var x = old;
        if (x.b >= 0 && numberIn(x.a) != null && numberIn(x.b) == null) {
            let a = x.a;
            x.a = x.b; x.b = a; x.test = swapped(x.test);
        }
        let b = if (x.b >= 0) smallIn(x.b) else x.n;
        if (b != null && x.b >= 0) { isChanged = true; x.b = NONE; x.n = b; }
        let a = numberIn(x.a);
        if (a != null && b != null) {
            let isTrue = isSo(x.test, a, b);
            isChanged = true;
            if (x.step is SetIf) { return known(x, if (isTrue) 1 else 0); }
            return if (isTrue) Ins { step: Step.Jump, n: x.c } else Ins { step: Step.Nothing };
        }
        // L'adresse d'un bloc de données ou d'un emplacement n'est jamais 0.
        if (b == 0 && (x.test is Equal || x.test is NotEqual) && x.a >= 0 && origin[x.a] >= 0) {
            let y = code[origin[x.a]];
            if (y.step is Address && y.a < NONE && y.b == NONE || y.step is Function) {
                if (x.step is SetIf) { return known(x, if (x.test is Equal) 0 else 1); }
                isChanged = true;
                return if (x.test is Equal) Ins { step: Step.Nothing } else Ins { step: Step.Jump, n: x.c };
            }
        }
        return x;
    }
    private method(bool) isSo(t: Test, a: int, b: int) {
        let c = a ^ 1 << 63; let d = b ^ 1 << 63;       // sans signe
        return match (t) {
            Equal => a == b; NotEqual => a != b; Less => a < b; GreaterEqual => a >= b; LessEqual => a <= b; Greater => a > b;
            Below => c < d; AboveEqual => c >= d; BelowEqual => c <= d; Above => c > d;
        };
    }

    // Un saut selon le résultat d'une comparaison : le saut compare lui-même.
    private method(Ins) tested(x: Ins, i: int) {
        if (!(x.step is Branch) || x.b != NONE || x.n != 0 || !(x.test is Equal || x.test is NotEqual)) { return x; }
        var from = origin[x.a];
        let isNext = i > 0 && r.code[i - 1].to == x.a;      // juste avant : rien n'a pu changer
        if (from < 0) { if (!isNext) { return x; } from = i - 1; }
        let y = if (isNext) r.code[i - 1] else code[from];
        let isFalse = x.test is Equal;
        if (y.step is SetIf && (isNext && y.to != y.a && y.to != y.b || isFixed(y.a) && isFixed(y.b))) {
            isChanged = true;
            return Ins { step: Step.Branch, test: if (isFalse) opposite(y.test) else y.test, a: y.a, b: y.b, n: y.n, c: x.c };
        }
        if (y.step is SetIfReal && (isNext || isFixed(y.a) && isFixed(y.b))) {
            isChanged = true;
            return Ins { step: Step.BranchReal, test: y.test, a: y.a, b: y.b, n: if (isFalse) 1 else 0, size: y.size, c: x.c };
        }
        return x;
    }

    // --- Les sauts ---

    private var labels: int[] = [];         // où est chaque étiquette

    private method clean() {
        code = r.code;
        labels = [-1; r.depths.length];
        for (let i, x in code) { if (x.step is Label) { labels[x.n] = i; } }
        shorten();
        code = r.code;
        removeUnreached();
    }

    // La première instruction que l'on fait en arrivant à cette étiquette.
    private method(int) firstAt(label: int) {
        var i = labels[label];
        while (i < code.length && (code[i].step is Label || code[i].step is Nothing)) { i++; }
        return i;
    }
    // Là où l'on arrive vraiment en allant à cette étiquette.
    private method(int) follow(label: int) {
        var l = label;
        for (let _ in 1..10) {
            let i = firstAt(l);
            if (i >= code.length || !(code[i].step is Jump) || code[i].n == l) { return l; }
            l = code[i].n;
        }
        return l;
    }

    private method(bool) ends(s: Step) { return s is Jump || s is Return || s is Stop; }

    // Un saut vers un autre saut va droit au but. S'il mène à un test sur ce que l'on vient de calculer, ce test se fait ici.
    private method shorten() {
        let targets = [NONE; code.length];          // un saut à faire ici, juste avant l'étiquette si c'en est une
        let tests = [NONE; code.length];            // le test à faire ici
        let afters: int[int] = [];                  // l'étiquette à placer après une instruction
        let after = (at: int) => {
            if (afters[at] == null) {
                var i = at;
                while (i > 0 && !(code[i].step is Label)) { i--; }
                r.depths.push(if (code[i].step is Label) r.depths[code[i].n] else 0);
                afters[at] = r.depths.length - 1;
            }
            return afters[at]!;
        };
        var last = Ins { step: Step.Stop };
        for (let i, x in code) {
            if (i == r.coldAt) { last = Ins { step: Step.Stop }; }
            if (x.step is Nothing) { continue; }
            let before = last;
            last = x;
            // Avant une étiquette, le programme y arrive de lui-même.
            if (!(x.step is Jump || x.step is Label) || !(before.step is Number || before.step is SetIf || before.step is SetIfReal)) { continue; }
            let at = firstAt(if (x.step is Jump) follow(x.n) else x.n);
            if (at >= code.length) { continue; }
            let test = code[at];
            if (!(test.step is Branch) || test.b != NONE || test.a != before.to) { continue; }
            isChanged = true;
            if (before.step is Number) { targets[i] = if (isSo(test.test, before.n, test.n)) follow(test.c) else after(at); }
            else { tests[i] = at; targets[i] = after(at); }
        }
        let main: Ins[] = []; let cold: Ins[] = [];
        for (let i, x in code) {
            let out = if (i < r.coldAt) main else cold;
            if (tests[i] != NONE) { out.push(code[tests[i]] with { c: follow(code[tests[i]].c) }); }
            if (targets[i] != NONE) {
                out.push(Ins { step: Step.Jump, n: targets[i] });
                if (x.step is Label) { out.push(x); }
                continue;
            }
            match (x.step) {
                Nothing => {}
                Jump => {
                    let target = follow(x.n);
                    if (target != x.n) { isChanged = true; }
                    out.push(x with { n: target });
                }
                Branch, BranchReal, CountDown => {
                    let target = follow(x.c);
                    if (target != x.c) { isChanged = true; }
                    out.push(x with { c: target });
                }
                else => out.push(x);
            }
            if (let label = afters[i]) { out.push(Ins { step: Step.Label, n: label }); }
        }
        r.setCode(main, cold);
    }

    private method removeUnreached() {
        for (let i, x in code) { if (x.step is Label) { while (labels.length <= x.n) { labels.push(-1); } labels[x.n] = i; } }
        let isReached = [false; code.length];
        let uses = [0; r.depths.length];
        let waiting = [0];
        while (waiting.length > 0) {
            var i = waiting.pop();
            while (i < code.length && !isReached[i]) {
                isReached[i] = true;
                let x = code[i];
                if (x.step is Return || x.step is Stop) { break; }
                if (x.step is Jump) { uses[x.n]++; i = labels[x.n]; continue; }
                if (x.step is Branch || x.step is BranchReal || x.step is CountDown) { uses[x.c]++; waiting.push(labels[x.c]); }
                i++;
            }
        }
        let main: Ins[] = []; let cold: Ins[] = [];
        var depth = 0;
        for (let i, x in code) {
            if (!isReached[i]) { isChanged = true; continue; }
            if (x.step is Jump) {           // vers ce qui suit
                var next = i + 1;
                let limit = if (i < r.coldAt) min(r.coldAt, code.length) else code.length;
                while (next < limit && (!isReached[next] || code[next].step is Label && code[next].n != x.n)) { next++; }
                if (next < limit && code[next].step is Label) { isChanged = true; continue; }
            }
            if (x.step is Label) {
                if (uses[x.n] == 0 && r.depths[x.n] == depth) { continue; }
                depth = r.depths[x.n];
            }
            (if (i < r.coldAt) main else cold).push(x);
        }
        r.setCode(main, cold);
    }

    // --- Diviser sans diviser ---

    private method lower() {
        survey();
        // Un reste par 2, 4, 8... que l'on compare seulement à 0 : ses derniers bits suffisent.
        let zeros = [0; r.reals.length];
        for (let x in code) {
            if ((x.step is Branch || x.step is SetIf) && x.b == NONE && x.n == 0 && (x.test is Equal || x.test is NotEqual)) { zeros[x.a]++; }
        }
        let main: Ins[] = []; let cold: Ins[] = [];
        for (let i, x in code) {
            let out = if (i < r.coldAt) main else cold;
            if (!(x.step is Divide || x.step is Modulo) || x.b != NONE || x.n == 0 || x.n == -1 || x.n == LEAST) { out.push(x); continue; }
            let isRest = x.step is Modulo;
            let make = (step: Step, a: int, b: int, n: int) => {
                let to = r.register();
                out.push(Ins { step: step, to: to, a: a, b: b, n: n });
                return to;
            };
            let size = abs(x.n);
            if (size == 1) { out.push(if (isRest) Ins { step: Step.Number, to: x.to, n: 0 } else Ins { step: Step.Copy, to: x.to, a: x.a }); continue; }
            let isPower = (size & size - 1) == 0;
            if (isRest && isPower && count[x.to] == 1 && reads[x.to] == zeros[x.to]) {
                out.push(Ins { step: Step.And, to: x.to, a: x.a, n: size - 1 });
                continue;
            }
            // Un nombre négatif s'arrondit vers 0 : il faut lui ajouter un peu avant, ou 1 après.
            if (isPower) {
                let bits = size.lowestBit()!;
                let more = make(Step.ShiftZero, make(Step.ShiftRight, x.a, NONE, 63), NONE, 64 - bits);
                let raised = make(Step.Add, x.a, more, 0);
                if (isRest) { out.push(Ins { step: Step.Subtract, to: x.to, a: make(Step.And, raised, NONE, size - 1), b: more }); continue; }
                let got = make(Step.ShiftRight, raised, NONE, bits);
                out.push(Ins { step: if (x.n < 0) Step.Negate else Step.Copy, to: x.to, a: got });
                continue;
            }
            var bits = 1;
            while (1 << bits < size) { bits++; }
            // Au plus près : un nombre de 63 bits suffit souvent. Sinon il en faut un de plus, que l'addition remplace.
            var less = 0;
            while (less < bits - 1 && size - restOf(size, 64 + less) > 1 << less + 1) { less++; }
            var high = make(Step.MultiplySigned, x.a, NONE, inverseOf(size, 64 + less));
            if (less == bits - 1) { high = make(Step.Add, high, x.a, 0); }
            let shifted = make(Step.ShiftRight, high, NONE, less);
            let got = make(Step.Add, shifted, make(Step.ShiftZero, x.a, NONE, 63), 0);
            if (!isRest) { out.push(Ins { step: if (x.n < 0) Step.Negate else Step.Copy, to: x.to, a: got }); continue; }
            out.push(Ins { step: Step.Subtract, to: x.to, a: x.a, b: make(Step.Multiply, got, NONE, size) });
        }
        r.setCode(main, cold);
    }

    private method(int) restOf(n: int, power: int) {
        var rest = 1;
        for (let _ in 1..power) { rest = rest * 2 % n; }
        return rest;
    }
    // 2 puissance `power`, divisé par n et arrondi au-dessus ; les 64 bits du bas de ce nombre, qui en a un peu plus.
    private method(int) inverseOf(n: int, power: int) {
        var rest = 1; var got = 0;
        for (let _ in 1..power) {
            rest *= 2;
            got *= 2;
            if (rest >= n) { rest -= n; got++; }
        }
        return got + 1;
    }

    // --- Les boucles ---

    // Le retour au début d'une boucle qui commence par un test : le test se fait ici, et le programme ne revient que s'il faut continuer.
    private method turnLoops() {
        survey();
        labels = [-1; r.depths.length];
        for (let i, x in code) { if (x.step is Label) { labels[x.n] = i; } }
        let afters: int[int] = [];
        let tests = [NONE; code.length];
        for (let i, x in code) {
            if (!(x.step is Jump) || i >= r.coldAt || labels[x.n] > i || r.depths[x.n] <= 0) { continue; }
            var at = labels[x.n] + 1;
            var length = 0;
            while (at < i && length < 7 && isPlain(code[at].step)) { at++; length++; }
            if (!(code[at].step is Branch || code[at].step is BranchReal)) { continue; }
            tests[i] = at;
            if (afters[at] == null) { r.depths.push(r.depths[x.n]); afters[at] = r.depths.length - 1; }
        }
        if (afters.length == 0) { return; }
        let main: Ins[] = []; let cold: Ins[] = [];
        for (let i, x in code) {
            let out = if (i < r.coldAt) main else cold;
            if (tests[i] == NONE) { out.push(x); }
            else {
                // Ce qui ne sert qu'au test a ses propres registres : chacun n'est ainsi toujours rempli qu'à un seul endroit.
                let first = labels[x.n] + 1;
                let news: int[int] = [];
                let renamed = (v: int) => if (v < 0) v else news[v] ?? v;
                let copy = (y: Ins) => y with { a: renamed(y.a), b: renamed(y.b), c: if (readsThird(y.step)) renamed(y.c) else y.c };
                for (let k in first..<tests[i]) {
                    var y = copy(code[k]);
                    if (y.to >= 0 && count[y.to] == 1 && reads[y.to] == readsBetween(y.to, first, tests[i])) {
                        r.reals.push(r.reals[y.to]);
                        r.numbers.push(r.numbers[y.to]);
                        news[y.to] = r.reals.length - 1;
                        y.to = r.reals.length - 1;
                    }
                    out.push(y);
                }
                let test = copy(code[tests[i]]);
                let back = afters[tests[i]]!;
                if (isLeaving(tests[i] + 1, r.depths[x.n])) {       // un seul saut, pour chaque tour qui continue
                    out.push(test);
                    out.push(Ins { step: Step.Jump, n: back });
                } else {
                    out.push(if (test.step is Branch) test with { test: opposite(test.test), c: back } else test with { n: 1 - test.n, c: back });
                    out.push(Ins { step: Step.Jump, n: test.c });
                }
            }
            if (let label = afters[i]) { out.push(Ins { step: Step.Label, n: label }); }
        }
        r.setCode(main, cold);
    }

    // Sort-on aussitôt des boucles de cette profondeur, à partir d'ici ?
    private method(bool) isLeaving(from: int, depth: int) {
        for (let i in from..min(from + 9, code.length - 1)) {
            let x = code[i];
            if (x.step is Return || x.step is Stop) { return true; }
            if (x.step is Jump) { return r.depths[x.n] >= 0 && r.depths[x.n] < depth; }
            if (x.step is Label && r.depths[x.n] >= 0 && r.depths[x.n] < depth) { return true; }
            if (!(x.step is Label) && !isPlain(x.step)) { return false; }
        }
        return false;
    }

    // Combien de fois ces instructions lisent ce registre.
    private method(int) readsBetween(v: int, first: int, last: int) {
        var n = 0;
        for (let k in first..last) {
            let x = code[k];
            if (x.a == v) { n++; }
            if (x.b == v) { n++; }
            if (readsThird(x.step) && x.c == v) { n++; }
        }
        return n;
    }

    // Les étiquettes où personne ne va plus, qui ne disent alors que le nombre de boucles autour.
    private method dropLabels() {
        let isUsed = [false; r.depths.length];
        for (let x in r.code) {
            if (x.step is Jump) { isUsed[x.n] = true; } else if (x.step is Branch || x.step is BranchReal || x.step is CountDown) { isUsed[x.c] = true; }
        }
        var i = 0;
        while (i < r.code.length && i < 9 && !(r.code[i].step is Label && isUsed[r.code[i].n])) {
            if (r.code[i].step is Label) { r.code[i] = Ins { step: Step.Nothing }; }
            i++;
        }
    }

    // --- Finir aussitôt ---

    // Beaucoup de fonctions commencent par un test qui suffit parfois à répondre : `if (n < 2) { return n; }`. Ce début est séparé du reste,
    // avec ses propres registres : il répond avant que la fonction n'ait fait de la place pour les siens. Voir m_select.gp.
    private method splitStart() {
        code = r.code;
        if (r.stacked > 0 || r.params.filter(p => r.reals[p]).length > 8 || r.params.filter(p => !r.reals[p]).length > 6) { return; }
        labels = [-1; r.depths.length];
        for (let i, x in code) { if (x.step is Label) { labels[x.n] = i; } }
        var at = 0;
        while (at < code.length && at < 7 && isPlain(code[at].step) && !isSlot(code[at].a)) { at++; }
        if (at >= code.length || !(code[at].step is Branch || code[at].step is BranchReal)) { return; }
        let test = code[at];
        let start = code.slice(0, at);
        var out = answerAt(at + 1);             // ce qui répond aussitôt
        var rest = labels[test.c];              // et où commence tout le reste
        if (out.length > 0) { start.push(test); }
        else {
            out = answerAt(rest);
            rest = at + 1;
            if (out.length == 0) { return; }
            start.push(if (test.step is Branch) test with { test: opposite(test.test) } else test with { n: 1 - test.n });
        }
        r.depths.push(0);
        let join = r.depths.length - 1;
        start[start.length - 1].c = join;
        start.pushAll(out);
        start.push(Ins { step: Step.Label, n: join });
        // Le reste a ses propres registres, qui partent de ceux du début.
        let isHere = [false; r.reals.length];
        let isKept = [false; r.reals.length];       // sa valeur sert encore dans le reste
        for (let p in r.params) { isHere[p] = true; isKept[p] = true; }
        for (let i, x in start) { if (x.to >= 0) { isHere[x.to] = true; if (i < at) { isKept[x.to] = true; } } }
        let news = [NONE; r.reals.length];
        let renamed = (v: int) => {
            if (v < 0 || !isHere[v]) { return v; }
            if (news[v] == NONE) {
                r.reals.push(r.reals[v]);
                r.numbers.push(r.numbers[v]);
                news[v] = r.reals.length - 1;
                if (isKept[v]) { start.push(Ins { step: Step.Copy, to: news[v], a: v }); }
            }
            return news[v];
        };
        let main: Ins[] = []; let cold: Ins[] = [];
        for (let i, old in code) {
            if (i <= at) { continue; }          // rien n'y revient : ce début n'a pas d'étiquette
            var x = old;
            x.to = renamed(x.to);
            x.a = renamed(x.a);
            x.b = renamed(x.b);
            if (readsThird(x.step)) { x.c = renamed(x.c); }
            if (hasList(x.step)) { r.lists.push(r.lists[x.c].map(renamed)); x.c = r.lists.length - 1; }
            (if (i < r.coldAt) main else cold).push(x);
        }
        if (rest != at + 1) { start.push(Ins { step: Step.Jump, n: test.c }); }
        start.pushAll(main);
        r.setCode(start, cold);
        code = r.code;
        removeUnreached();
        for (let i, x in r.code) { if (x.step is Label && x.n == join) { r.entry = i + 1; break; } }
    }

    // Quelques calculs, puis la fin de la fonction ; ou rien, si ce n'est pas cela qui commence ici.
    private method(Ins[]) answerAt(from: int) {
        let out: Ins[] = [];
        var i = from;
        for (let _ in 1..12) {
            if (i >= code.length || out.length > 5) { return []; }
            let x = code[i];
            if (x.step is Return) {
                if (x.n > 0) { return []; }
                out.push(x);
                return out;
            }
            if (x.step is Jump) { i = labels[x.n]; continue; }
            if (!(x.step is Label)) {
                if (!isPlain(x.step) || isSlot(x.a)) { return []; }
                out.push(x);
            }
            i++;
        }
        return [];
    }

    // Une instruction que l'on peut écrire à deux endroits sans rien changer.
    private method(bool) isPlain(s: Step) {
        return !(s is Label || ends(s) || s is Branch || s is BranchReal || s is CountDown || hasList(s) || s is MoveBytes || s is FillBytes || s is Mark);
    }
}
