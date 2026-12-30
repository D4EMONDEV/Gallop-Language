// Rend plus rapides les fonctions déjà traduites en instructions simples, avant qu'elles ne reçoivent de vrais registres.
//
// 1. Une petite fonction est recopiée à la place de son appel : il n'y a plus d'appel, et ses paramètres deviennent souvent des nombres connus.
// 2. Ce que l'on connaît d'avance est calculé tout de suite : un nombre, une copie, l'adresse d'un champ, un test. Ce qui n'est alors jamais atteint disparaît.
// 3. Une division par un nombre connu devient une multiplication, bien plus rapide.
// 4. Une boucle vérifie à la fin de chaque tour si elle continue, et non au début : un saut de moins.
// 5. Ce qui sert rarement, comme agrandir un tableau ou annoncer une erreur, est mis à l'écart, à la fin de la fonction : le reste garde ses registres.
// 6. Une fonction qui finit par s'appeler elle-même recommence à son début (m_recursion.gp). Une petite qui s'appelle plusieurs fois fait ces appels sur place.
// 7. Une fonction qui répond souvent dès ses premières lignes ne range rien avant de savoir s'il faut aller plus loin.
// 8. Un morceau qui mène ailleurs se place juste avant là où il mène : un saut de moins.
// 9. Un chemin sur lequel la réponse d'un test est déjà connue passe devant lui sans s'arrêter.
// 10. Une petite boucle dont le nombre de tours est connu disparaît : ses tours s'écrivent l'un après l'autre (m_turns.gp).
// 11. La vérification d'un calcul qui ne peut pas dépasser disparaît (m_ranges.gp).
//
// Un registre « fixe » est rempli à un seul endroit de la fonction. Sa valeur est alors la même partout où on le lit.
import m_counts;
import m_ir;
import m_loops;
import m_pairs;
import m_recursion;
import m_registers;
import m_turns;

private let SMALL = 14;             // au plus, pour une fonction recopiée à chaque appel
private let SMALL_IN_LOOP = 30;     // de même, quand l'appel est dans une boucle
private let ONCE = 120;             // et si elle n'est appelée qu'à cet endroit
private let TOTAL = 60;             // avec ce qu'elle garde à l'écart
private let TOO_LONG = 4000;
private let ITSELF = 2000;          // la longueur d'une fonction recopiée en elle-même, fois le nombre de ses appels
private let NESTED = 26;            // au plus, pour une fonction dont chaque copie est une boucle dans l'autre
private let NESTED_LONG = 400;      // et sa longueur, une fois recopiée
// Les méthodes du moteur qui servent rarement : les appels qui y mènent sont mis à l'écart, et ne gênent plus le reste.
private let RARE = ["takeSlowly", "giveSlowly", "passHandful", "growText", "appendSlowly", "growList", "destroy", "destroyText", "panic", "farCase", "openRoom",
    "runDestructor", "wait", "giveMarked"];
// Ces fonctions du moteur ne retirent 1 à aucun compteur de références, et n'en regardent aucun : la première note seulement, dans un texte, combien
// il a de lettres. Voir m_counts.gp.
private let QUIET = ["countChars"];
private let LEAST = -0x80000000;
private let MOST = 0x7FFFFFFF;

// Un test atteint par une étiquette : où il est, le registre dont il dépend, et ce que l'on en garde.
private struct Asked { at: int; value: int; mask: int; }

class Optimizer {
    let routines: Routine?[];           // chaque fonction, par son numéro
    let blocks: DataBlock[] = [];       // les données du programme
    private let isRare: bool[] = [];
    let isOnce: bool[] = [];            // appelée à un seul endroit, et connue de personne d'autre
    private let states: int[] = [];     // 0 : à faire, 1 : en cours, 2 : faite
    private let isQuiet: bool[] = [];   // elle ne touche à aucun compteur de références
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
        for (let f in routines) { isRare.push(f != null && RARE.contains(f.name)); isQuiet.push(f != null && QUIET.contains(f.name)); }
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
        // Une fonction qui va être recopiée en elle-même : autant de vérifications en moins dans chaque copie.
        if (f.code.any(x => x.step is Call && x.n == id) && f.code.any(x => x.step is Branch && isOver(x.test))) {
            Reuser { r: f, isReader: isReader, onlySure: true }.run();
            simplify();
        }
        let first = copyOf(f);
        let cost = costOf(f);
        let repeater = Repeater { r: f, id: id, isSmall: cost > 0 && cost <= SMALL + 4 };
        if (repeater.run()) {
            simplify();
            turnsOf = repeater.turns;
            nest(id, f, first, repeater.levels);
        } else { unroll(id, f); }
        isReader[id] = !f.code.any(x => !(x.step is Call && x.n == id) && changes(x));
        costs[id] = costOf(f);
        states[id] = 2;
    }

    // Cette instruction change-t-elle autre chose que ce que la fonction garde pour elle ? Un appel qui ne change rien ne se fait pas deux fois.
    private method(bool) changes(x: Ins) {
        return match (x.step) {
            Call => !isReader[x.n];
            Store, StoreNumber, AddNumber, CountDown => !isSlot(x.a);
            CallAt, CallC, System, MoveBytes, FillBytes, Exchange, AddTogether, Order => true;
            Load => x.about is Fresh;
            else => false;
        };
    }

    // Les dernières retouches : elles ne valent rien dans une fonction que l'on recopie encore. Entre les deux, on retire les vérifications inutiles,
    // en regardant toutes les fonctions à la fois : voir m_ranges.gp.
    method openLoops(f: Routine) {
        r = f;
        unrollLoops(f.name == "main");
    }
    method finish(f: Routine) {
        r = f;
        lower();
        simplify();
        addPlainly();
        turnLoops();
        reuse();                                // les petites struct sont maintenant dans des registres
        if (jumpAhead()) { simplify(); reuse(); }
        if (Holder { r: f, isReader: isReader, isQuiet: isQuiet }.run()) { clean(); reuse(); }
        if (Mover { r: f, isReader: isReader }.run()) { reuse(); }
        Pairer { r: f, isReader: isReader }.run();
        Keeper { r: f, isReader: isReader }.run();
        arrange();
        clean();
        for (let s, isUsed in usedSlots(f)) { if (!isUsed) { f.slots[s] = 0; } }       // ce qui est maintenant dans des registres
        dropLabels();
        splitStart();
    }
    // Voir m_turns.gp. Un petit tableau de taille fixe dont tous les indices sont maintenant connus tient dans des registres.
    private method unrollLoops(isOnce: bool) {
        for (let _ in 1..4) {
            if (!Unroller { r: r, isReader: isReader, isOnce: isOnce }.run()) { return; }
            simplify();
            if (Splitter { r: r }.run()) { simplify(); }
        }
    }
    private method(bool[]) usedSlots(f: Routine) {
        let used = [false; f.slots.length];
        for (let x in f.code) {
            if (isSlot(x.a)) { used[slotOf(x.a)] = true; }
            if ((x.step is CallC or Return) && x.n > 0) { used[x.n - 1] = true; }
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
        return if (total > TOTAL + cost && !isOnce[f.id]) 0 else cost;      // appelée à un seul endroit, elle n'y prend pas plus de place qu'ailleurs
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
                if (ends(x.step) || x.step is Branch or BranchReal or CountDown) { break; }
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
        let first = copyOf(f);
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

    // De même quand elle recommence déjà à son début au lieu de s'appeler une dernière fois : voir m_recursion.gp. Chaque copie n'ajoute alors qu'une
    // boucle dans l'autre, et toutes comptent leurs tours et leurs additions au même endroit.
    private method nest(id: int, f: Routine, first: Routine, levels: int) {
        let cost = costOf(first);
        if (cost == 0 || cost > NESTED || !isCalled(f, id)) { return; }
        let own = Repeater { r: copyOf(first), id: id, kind: Inner.OwnSum };
        let into = Repeater { r: copyOf(first), id: id, kind: Inner.SameSum };
        if (!own.run() || !into.run()) { return; }
        for (let x in [own.r, into.r]) { r = x; simplify(); }
        r = f;
        for (let _ in 1..levels) {
            if (!isCalled(f, id) || f.coldAt > NESTED_LONG) { return; }
            survey();
            let main: Ins[] = []; let cold: Ins[] = [];
            let isDone = [false; f.code.length];        // ces additions sont faites par les copies ; plusieurs appels peuvent attendre la leur
            for (let i, x in f.code) {
                if (isDone[i]) { continue; }
                if (!(x.step is Call) || x.n != id || i >= f.coldAt) { (if (i < f.coldAt) main else cold).push(x); continue; }
                let added = if (into.sum == NONE) -1 else whereAdded(i);
                if (added >= 0) { isDone[added] = true; if (into.laps != NONE) { isDone[added - 1] = true; } }
                let copy = if (added < 0) own else into;
                let firsts = [main.length, cold.length, f.reals.length, f.lists.length];
                include(if (added < 0) x else x with { to: NONE }, copy.r, 0, main, cold);
                share(copy.turns + firsts[2], turnsOf, main, cold, firsts);
                if (added >= 0) { share(copy.sum + firsts[2], f.code[added].to, main, cold, firsts); if (copy.laps != NONE) { share(copy.laps + firsts[2], lapsAt(added), main, cold, firsts); } }
            }
            f.setCode(main, cold);
            simplify();
        }
    }
    private var turnsOf: int = NONE;

    // Ce registre d'une copie est celui de la fonction elle-même.
    private method share(old: int, new_: int, main: Ins[], cold: Ins[], firsts: int[]) {
        for (let k, out in [main, cold]) {
            for (let i in firsts[k]..<out.length) {
                var x = out[i];
                if (x.to == old) { x.to = new_; }
                if (x.a == old) { x.a = new_; }
                if (x.b == old) { x.b = new_; }
                if (readsThird(x.step) && x.c == old) { x.c = new_; }
                out[i] = x;
            }
        }
        for (let i in firsts[3]..<r.lists.length) { for (let k, v in r.lists[i]) { if (v == old) { r.lists[i][k] = new_; } } }
    }

    // L'addition qui suit cet appel, `s = s + résultat`, si son résultat ne sert qu'à elle et que rien n'y regarde s entre-temps ; sinon -1.
    private method(int) whereAdded(call: int) {
        let v = r.code[call].to;
        if (v < 0 || count[v] != 1 || !(reads[v] is 1 or 4)) { return -1; }     // 4 : elle compte aussi les tours de la somme, voir m_recursion.gp
        var i = call + 1;
        while (i < r.coldAt && i < r.code.length) {
            let x = r.code[i];
            if (x.a == v || x.b == v) { break; }
            if (x.step is Label or Branch or BranchReal or CountDown || ends(x.step)) { return -1; }
            i++;
        }
        if (i >= r.coldAt || i >= r.code.length) { return -1; }
        let isCounted = reads[v] == 4;
        if (isCounted && !(r.code[i].step is Branch && r.code[i].test is AddOver && isSameWork(r.code[i], r.code[i + 1]))) { return -1; }
        let y = r.code[if (isCounted) i + 1 else i];
        if (!(y.step is Add) || y.scale != 1 || y.a != y.to || y.b != v) { return -1; }
        for (let k in call + 1..<i) {
            let x = r.code[k];
            if (x.to == y.to || x.a == y.to || x.b == y.to || readsThird(x.step) && x.c == y.to || hasList(x.step) && r.lists[x.c].contains(y.to)) { return -1; }
        }
        return if (isCounted) i + 1 else i;
    }

    // Ce qui compte les tours de la somme où se fait cette addition : l'écart de son test y ajoute 1.
    private method(int) lapsAt(added: int) {
        let far = r.code[added - 1].c;
        let sum = r.code[added].to;
        let from = r.code.indexOf(Ins { step: Step.Label, n: far })!;
        for (let i in from..<r.code.length) { if (r.code[i].step is Add && r.code[i].to == r.code[i].a && r.code[i].to != sum) { return r.code[i].to; } }
        return NONE;
    }

    private method(bool) isCalled(f: Routine, id: int) {
        for (let i in 0..<min(f.coldAt, f.code.length)) { if (f.code[i].step is Call && f.code[i].n == id) { return true; } }
        return false;
    }
    private method(Routine) copyOf(f: Routine) {
        return f with { params: f.params.copy(), code: f.code.copy(), reals: f.reals.copy(), numbers: f.numbers.copy(), slots: f.slots.copy(),
            depths: f.depths.copy(), lists: f.lists.map(l => l.copy()) };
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
        for (let k, a in args) { main.push(Ins { step: Step.Copy, to: f.params[k] + first, a: a }); }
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
            if (countEarly(r, count)) { for (let v, n in count) { if (n != 1) { origin[v] = -1; } } }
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
            Negate => { if (let n = numberIn(x.a)) { return known(x, wrap(-n)); } }
            Invert => { if (let n = numberIn(x.a)) { return known(x, ~n); } }
            Load => {
                x = placed(x, true);
                if (isBlock(x.a) && x.b == NONE && blockOf(x.a) < blocks.length && !r.reals[x.to]) {
                    if (let n = blocks[blockOf(x.a)].numberAt(x.n, x.size)) { return known(x, n); }
                }
            }
            Store, StoreNumber, AddNumber => { x = placed(x, true); }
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
            SetIf => { x = compared(x, i); }
            Branch => { x = tested(compared(x, i), i); }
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
        let isEither = x.step is Add or Multiply or And or Or or Xor;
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
        if (x.b >= 0 && (fits(b) || x.step is And && b == 0xFFFFFFFF)) { isChanged = true; x.b = NONE; x.n = b; }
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
        if (from < 0 || !(x.step is Add or Subtract)) { return x; }
        let before = code[from];
        if (before.step is Add && before.b == NONE && isFixed(before.a)) {
            let all = before.n + (if (x.step is Add) n else -n);
            if (fits(all) && fits(-all)) { isChanged = true; return Ins { step: Step.Add, to: x.to, a: before.a, n: all }; }
        }
        return x;
    }

    private method(int?) resultOf(step: Step, a: int, b: int) {
        return match (step) {
            Add => wrap(a + b); Subtract => wrap(a - b); Multiply => wrap(a * b); And => a & b; Or => a | b; Xor => a ^ b;
            ShiftLeft => a << (b & 63); ShiftRight => a >> (b & 63); ShiftZero => a >>> (b & 63);
            Divide => if (b is 0 or -1) null else a / b;
            Modulo => if (b is 0 or -1) null else a % b;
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
                    if (y.step is Add && y.b == NONE && isFixed(y.a) && fits(wrap(x.n + y.n * x.scale))) { x.n = wrap(x.n + y.n * x.scale); x.b = y.a; isChanged = true; continue; }
                    if (y.step is ShiftLeft && y.b == NONE && isFixed(y.a) && y.n > 0 && y.n <= 3 && x.scale << y.n <= 8) {
                        x.b = y.a; x.scale <<= y.n; isChanged = true; continue;
                    }
                }
            }
            if (x.a < 0) { return x; }
            let from = origin[x.a];
            if (from < 0) { return x; }
            let y = code[from];
            if (y.step is Add && y.b == NONE && isFixed(y.a) && fits(wrap(x.n + y.n))) { x.a = y.a; x.n = wrap(x.n + y.n); isChanged = true; continue; }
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

    private method(Ins) compared(old: Ins, at: int) {
        var x = old;
        if (x.b >= 0 && numberIn(x.a) != null && numberIn(x.b) == null && !(x.test is SubOver or SubFits)) {
            let a = x.a;
            x.a = x.b; x.b = a; x.test = swapped(x.test);
        }
        let b = if (x.b >= 0) smallIn(x.b) else x.n;
        if (b != null && x.b >= 0) { isChanged = true; x.b = NONE; x.n = b; }
        // Un compteur qui vient de partir : le premier test d'une boucle est souvent joué d'avance.
        let a = numberIn(x.a) ?? (if (b != null && x.step is Branch && x.a >= 0 && count[x.a] != 1) numberBefore(x.a, at) else null);
        if (a != null && b != null) {
            let isTrue = isSo(x.test, a, b);
            isChanged = true;
            if (x.step is SetIf) { return known(x, if (isTrue) 1 else 0); }
            return if (isTrue) Ins { step: Step.Jump, n: x.c } else Ins { step: Step.Nothing };
        }
        // L'adresse d'un bloc de données ou d'un emplacement n'est jamais 0.
        if (b == 0 && x.test is Equal or NotEqual && x.a >= 0 && origin[x.a] >= 0) {
            let y = code[origin[x.a]];
            if (y.step is Address && y.a < NONE && y.b == NONE || y.step is Function) {
                if (x.step is SetIf) { return known(x, if (x.test is Equal) 0 else 1); }
                isChanged = true;
                return if (x.test is Equal) Ins { step: Step.Nothing } else Ins { step: Step.Jump, n: x.c };
            }
        }
        return x;
    }

    // Un saut selon le résultat d'une comparaison : le saut compare lui-même.
    private method(Ins) tested(x: Ins, i: int) {
        if (!(x.step is Branch) || x.b != NONE || x.n != 0 || !(x.test is Equal or NotEqual)) { return x; }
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
        while (i < code.length && code[i].step is Label or Nothing) { i++; }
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

    private method(bool) ends(s: Step) { return s is Jump or Return or Stop; }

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
            if (!(x.step is Jump or Label) || !(before.step is Number or SetIf or SetIfReal)) { continue; }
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

    // « d[k] ?? 0 » range d'abord si la clé existe, puis le demande aussitôt : chacun des deux chemins connaît pourtant la réponse.
    private method(Asked?) askedAt(label: int) {
        var i = firstAt(follow(label));
        var value = NONE; var mask = -1;
        if (i < code.length && code[i].step is And && code[i].b == NONE && reads[code[i].to] == 1) {
            value = code[i].a; mask = code[i].n;
            let kept = code[i].to;
            i++;
            while (i < code.length && code[i].step is Nothing) { i++; }
            if (i < code.length && code[i].a != kept) { return null; }
        }
        if (i >= code.length || !(code[i].step is Branch) || code[i].b != NONE) { return null; }
        return Asked { at: i, value: if (value == NONE) code[i].a else value, mask: mask };
    }

    // Le nombre que contient ce registre juste avant cette instruction, si on vient de l'y mettre.
    private method(int?) numberBefore(v: int, at: int) {
        for (let k in at - 1..max(at - 12, if (at >= r.coldAt) r.coldAt else 0) by -1) {
            let x = code[k];
            if (x.step is Label || ends(x.step)) { return null; }
            if (x.to != v) { continue; }
            if (x.step is Number) { return x.n; }
            if (!(x.step is Copy)) { return null; }
            return numberIn(x.a) ?? (if (origin[x.a] >= 0 && code[origin[x.a]].step is Number) code[origin[x.a]].n else null);
        }
        return null;
    }

    private method(bool) jumpAhead() {
        survey();
        labels = [-1; r.depths.length];
        for (let i, x in code) { if (x.step is Label) { labels[x.n] = i; } }
        let isTurn = [false; r.depths.length];      // l'étiquette d'une boucle : on n'y entre que par son début
        for (let i, x in code) {
            if (x.step is Jump && labels[x.n] < i) { isTurn[x.n] = true; }
            if ((x.step is Branch or BranchReal or CountDown) && labels[x.c] < i) { isTurn[x.c] = true; }
        }
        let targets = [NONE; code.length];
        let afters: int[int] = [];
        var isFound = false;
        for (let i, x in code) {
            let isTest = x.step is Branch or BranchReal;
            if (!isTest && !(x.step is Jump or Label)) { continue; }
            let label = if (isTest) x.c else x.n;
            if (isTurn[label] || isTurn[follow(label)]) { continue; }
            let asked = askedAt(label) ?? continue;
            // Un saut pris parce que ce registre vaut ce nombre le dit aussi.
            let isSame = x.step is Branch && x.test is Equal && x.b == NONE && x.a == asked.value;
            let n = (if (isSame) x.n else numberBefore(asked.value, i)) ?? continue;
            let test = code[asked.at];
            if (isSo(test.test, n & asked.mask, test.n)) { targets[i] = follow(test.c); }
            else {
                if (afters[asked.at] == null) {
                    var k = asked.at;
                    while (k > 0 && !(code[k].step is Label)) { k--; }
                    r.depths.push(if (code[k].step is Label) r.depths[code[k].n] else 0);
                    afters[asked.at] = r.depths.length - 1;
                }
                targets[i] = afters[asked.at]!;
            }
            isFound = true;
        }
        if (!isFound) { return false; }
        let main: Ins[] = []; let cold: Ins[] = [];
        for (let i, x in code) {
            let out = if (i < r.coldAt) main else cold;
            if (targets[i] == NONE) { out.push(x); }
            else if (x.step is Branch or BranchReal) { out.push(x with { c: targets[i] }); }
            else {
                out.push(Ins { step: Step.Jump, n: targets[i] });
                if (x.step is Label) { out.push(x); }
            }
            if (let label = afters[i]) { out.push(Ins { step: Step.Label, n: label }); }
        }
        r.setCode(main, cold);
        return true;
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
                if (x.step is Return or Stop) { break; }
                if (x.step is Jump) { uses[x.n]++; i = labels[x.n]; continue; }
                if (x.step is Branch or BranchReal or CountDown) { uses[x.c]++; waiting.push(labels[x.c]); }
                i++;
            }
        }
        let main: Ins[] = []; let cold: Ins[] = [];
        var depth = 0;
        for (let i, x in code) {
            if (!isReached[i]) { isChanged = true; continue; }
            if (x.step is Jump or Branch or BranchReal) {           // vers ce qui suit
                let to = if (x.step is Jump) x.n else x.c;
                var next = i + 1;
                let limit = if (i < r.coldAt) min(r.coldAt, code.length) else code.length;
                while (next < limit && (!isReached[next] || code[next].step is Label && code[next].n != to)) { next++; }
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
            if ((x.step is Branch or SetIf) && x.b == NONE && x.n == 0 && x.test is Equal or NotEqual) { zeros[x.a]++; }
        }
        let main: Ins[] = []; let cold: Ins[] = [];
        for (let i, x in code) {
            let out = if (i < r.coldAt) main else cold;
            if (!(x.step is Divide or Modulo) || x.b != NONE || x.n is 0 or -1 or LEAST) { out.push(x); continue; }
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
            got = got << 1;
            if (rest >= n) { rest -= n; got++; }
        }
        return got + 1;
    }

    // --- Ajouter sans sauter ---

    // Dans une boucle, `if (x > 500) { n++; }` : le processeur parie sur chaque test, et un pari perdu lui coûte vingt fois plus que le test. Mieux
    // vaut ajouter 0 ou 1, sans sauter. Il y a un ou deux tests, joints par && ou ||.
    private method addPlainly() {
        survey();
        uses = [0; r.depths.length];
        for (let x in code) {
            if (x.step is Jump) { uses[x.n]++; } else if (x.step is Branch or BranchReal or CountDown) { uses[x.c]++; }
        }
        let main: Ins[] = [];
        let end = min(r.coldAt, code.length);
        var depth = 0;
        var i = 0;
        while (i < end) {
            let x = code[i];
            if (x.step is Label) { depth = r.depths[x.n]; }
            let next = if (depth > 0 && x.step is Branch) addAt(i, end, main) else null;
            if (next == null) { main.push(x); }
            i = next ?? i + 1;
        }
        r.setCode(main, code.slice(end, code.length));
    }
    private var uses: int[] = [];

    // Où continuer après ce test et l'addition qui en dépend ; null s'il s'agit d'autre chose.
    private method(int?) addAt(from: int, end: int, out: Ins[]) {
        let first = code[from];
        if (isOver(first.test)) { return null; }
        let numbers: Ins[] = [];            // jamais changés : ils peuvent passer devant
        let skip = (at: int) => {
            var k = at;
            while (k < end && (code[k].step is Nothing || code[k].step is Number && count[code[k].to] == 1)) { numbers.push(code[k]); k++; }
            return k;
        };
        var i = skip(from + 1);
        let second = if (i < end && code[i].step is Branch && !isOver(code[i].test)) code[i] else null;
        if (second != null) { i = skip(i + 1); }
        // Une égalité est presque toujours fausse, et le pari presque toujours gagné ; mais n % 2 == 0 est vrai une fois sur deux.
        let isEqual = first.test is Equal or NotEqual;
        if (second == null && isEqual && (first.b >= 0 || first.n != 0 || first.a < 0 || origin[first.a] < 0 || !(code[origin[first.a]].step is And))) { return null; }
        // L'addition ne peut être atteinte que par ces tests.
        var isEither = false;
        while (i < end && code[i].step is Label) {
            if (second == null || code[i].n != first.c || uses[first.c] != 1) { return null; }
            isEither = true;
            i = skip(i + 1);
        }
        if (i + 1 >= end) { return null; }
        let sure = if (code[i].step is Branch && isOver(code[i].test) && isSameWork(code[i], code[i + 1])) code[i] else null;      // l'addition s'arrête si elle va trop loin
        if (sure != null) { i++; }
        let sum = code[i];
        let isPart = sum.b >= 0;
        let isLess = sum.step is Subtract;
        if (!(sum.step is Add) && !isLess || sum.a != sum.to || sum.to < 0 || sum.b == sum.to || isPart && sum.scale != 1 || !isPart && ![1, 2, 4, 8].contains(wrap(abs(sum.n))) || isPart && sum.n != 0) { return null; }
        let after = skip(i + 1);
        let isAfter = (label: int) => {
            var k = after;
            if (k < end && code[k].step is Jump) { return code[k].n == label; }
            while (k < end && code[k].step is Label) { if (code[k].n == label) { return true; } k++; }
            return false;
        };
        if (!isAfter((second ?? first).c) || !isEither && !isAfter(first.c)) { return null; }
        let fresh = () => { r.reals.push(false); r.numbers.push(null); return r.reals.length - 1; };
        let ask = (test: Ins, isSo: bool) => {
            let to = fresh();
            out.push(test with { step: Step.SetIf, test: if (isSo) test.test else opposite(test.test), to: to, c: NONE });
            return to;
        };
        // Quand l'addition n'a pas lieu, elle ajoute 0, et ne va donc jamais trop loin.
        let add = (step: Step, part: int) => {
            if (sure != null) { out.push(sure with { test: overTest(step), a: sum.a, b: part, n: 0 }); }
            out.push(sum with { step: step, b: part, n: 0 });
        };
        out.pushAll(numbers);
        var found = ask(first, isEither);
        if (second != null) {
            let other = ask(second, false);
            let both = fresh();
            out.push(Ins { step: if (isEither) Step.Or else Step.And, to: both, a: found, b: other });
            found = both;
        }
        if (isPart) {
            let mask = fresh(); let part = fresh();
            out.push(Ins { step: Step.Negate, to: mask, a: found });
            out.push(Ins { step: Step.And, to: part, a: mask, b: sum.b });
            add(sum.step, part);
        }
        else {
            if (abs(sum.n) > 1) {
                let more = fresh();
                out.push(Ins { step: Step.ShiftLeft, to: more, a: found, n: sum.n.lowestBit()! });
                found = more;
            }
            add(if (isLess == (sum.n > 0)) Step.Subtract else Step.Add, found);
        }
        return after;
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
            if (!(code[at].step is Branch or BranchReal)) { continue; }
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
        clean();            // si le premier tour se fait toujours, on n'y entre plus par un saut : la boucle est d'un seul morceau
    }

    // Sort-on aussitôt des boucles de cette profondeur, à partir d'ici ?
    private method(bool) isLeaving(from: int, depth: int) {
        for (let i in from..min(from + 9, code.length - 1)) {
            let x = code[i];
            if (x.step is Return or Stop) { return true; }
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

    // `si c, va à X ; B ; va à L ; X: ... ; L:` : si rien n'arrive à L de soi-même, B se place juste avant. Le test s'inverse, et il y a un saut
    // de moins à faire des deux côtés.
    private method arrange() {
        code = r.code;
        labels = [-1; r.depths.length];
        for (let i, x in code) { if (x.step is Label) { labels[x.n] = i; } }
        let end = min(r.coldAt, code.length);
        let moved: int[int] = [];           // pour une étiquette, le test dont la suite se place avant elle
        let afters: int[int] = [];          // où reprend le code après ce test ; on y arrive maintenant de soi-même : rien d'autre ne peut s'y placer
        let isMoved = [false; code.length];
        var depth = 0;
        let befores: int[int] = [];         // l'étiquette et la profondeur que reçoit cette suite
        for (let i in 0..<end) {
            let x = code[i];
            if (x.step is Label) { depth = r.depths[x.n]; }
            if (!(x.step is Branch or BranchReal) || isMoved[i]) { continue; }
            let to = labels[x.c];
            if (to <= i + 1 || to >= end) { continue; }
            let last = lastBefore(to);
            if (last <= i || !(code[last].step is Jump)) { continue; }
            var at = labels[code[last].n];
            if (at <= to || at >= end) { continue; }
            while (code[at - 1].step is Label or Nothing) { at--; }
            // Deux morceaux ne se placent pas au même endroit, ni là où un autre, en partant, laisse maintenant passer.
            if (at <= to || !ends(code[at - 1].step) || moved[at] != null || moved[last + 1] != null) { continue; }
            moved[at] = i;
            afters[i] = last + 1;
            for (let k in i + 1..last) { isMoved[k] = true; }
            r.depths.push(min(depth, r.depths[code[last].n]));
            befores[i] = r.depths.length - 1;
        }
        if (moved.length == 0) { return; }
        let main: Ins[] = [];
        rearrange(main, 0, end, moved, befores, afters);
        r.setCode(main, code.slice(end, code.length));
    }
    private method rearrange(out: Ins[], from: int, to: int, moved: int[int], befores: int[int], afters: int[int]) {
        var i = from;
        while (i < to) {
            var x = code[i];
            if (let test = moved[i]) {
                out.push(Ins { step: Step.Label, n: befores[test]! });
                rearrange(out, test + 1, afters[test]!, moved, befores, afters);
            }
            i++;
            if (let label = befores[i - 1]) {
                i = afters[i - 1]!;
                if (x.step is Branch) { x.test = opposite(x.test); } else { x.n = 1 - x.n; }
                x.c = label;
            }
            out.push(x);
        }
    }
    private method(int) lastBefore(at: int) {
        var i = at - 1;
        while (i >= 0 && code[i].step is Nothing) { i--; }
        return i;
    }

    // Les étiquettes où personne ne va plus, qui ne disent alors que le nombre de boucles autour.
    private method dropLabels() {
        let isUsed = [false; r.depths.length];
        for (let x in r.code) {
            if (x.step is Jump) { isUsed[x.n] = true; } else if (x.step is Branch or BranchReal or CountDown) { isUsed[x.c] = true; }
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
        if (at >= code.length || !(code[at].step is Branch or BranchReal)) { return; }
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
        // Un compteur et une somme qui commencent : voir m_recursion.gp. Ici, ce ne sont encore que des nombres.
        let known: int[int] = [];
        let first: int[int] = [];           // ce que l'on sait au moment du test, et que la réponse immédiate ne change pas
        for (let i, x in start) {
            if (x.step is Add && x.b >= 0 && x.scale == 1) {
                let isLeft = known[x.b] == null;
                if (let n = known[if (isLeft) x.a else x.b]) {
                    let other = if (isLeft) x.b else x.a;
                    if (n == 0) { start[i] = Ins { step: Step.Copy, to: x.to, a: other }; }
                    else if (fits(n)) { start[i] = x with { a: other, b: NONE, n: n }; }
                }
            }
            if (x.to < 0) { continue; }
            if (x.step is Number) { known[x.to] = x.n; } else { known.remove(x.to); }
            if (i >= at) { continue; }
            if (x.step is Number) { first[x.to] = x.n; } else { first.remove(x.to); }
        }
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
                if (isKept[v]) {
                    let n = first[v];
                    start.push(if (n == null) Ins { step: Step.Copy, to: news[v], a: v } else Ins { step: Step.Number, to: news[v], n: n });
                }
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
        return !(s is Label || ends(s) || s is Branch or BranchReal or CountDown || hasList(s) || s is MoveBytes or FillBytes or Mark);
    }
}
