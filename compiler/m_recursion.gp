// Une fonction dont le dernier geste est de s'appeler elle-même recommence à son début au lieu de s'appeler.
//
// `return somme(n - 1, total + n);` : elle n'a plus rien à faire après cet appel. `return 1 + longueur(n.suite);` : elle garde de côté ce qu'il
// faudra ajouter. `return fib(n - 1) + fib(n - 2);` aussi, pour le second appel ; m_optimize.gp fait ensuite le premier sur place. Mais pas entre
// nombres à virgule, où l'ordre des additions change le résultat.
//
// Un programme s'arrête quand un int va trop loin, mais ces additions ne se font plus dans l'ordre où il les a écrites : la somme peut dépasser un
// moment ce que contient un int, puis y revenir. Un second nombre compte donc les tours qu'elle fait ; à la fin, s'il ne vaut pas 0, le programme
// s'arrête, et sinon la somme est juste.
//
// Une récursion sans fin doit toujours s'arrêter avec son message : de temps en temps, l'appel se fait vraiment, et la pile se remplit.
import m_ir;
import m_registers;

private let TURNS = 1000;           // combien de fois une fonction recommence avant de s'appeler vraiment

enum Inner {
    No,             // la fonction elle-même
    OwnSum,         // une copie, à placer dans la fonction : elle compte ses tours avec elle
    SameSum,        // de même, et elle ajoute son résultat à la somme de la fonction au lieu de le renvoyer
}

class Repeater {
    let r: Routine;
    let id: int;
    let kind: Inner = Inner.No;
    let isSmall: bool = false;      // assez petite pour que m_optimize.gp la recopie en elle-même telle quelle
    var levels: int = 0;            // combien de fois la recopier ensuite en elle-même
    var turns: int = NONE;          // les registres du compteur et de la somme
    var sum: int = NONE;
    var laps: int = NONE;           // combien de fois la somme a fait le tour des int ; NONE si on ne le regarde pas
    private var code: Ins[] = [];
    private var labels: int[] = [];
    private var count: int[] = [];  // combien d'instructions remplissent chaque registre, et combien le lisent
    private var reads: int[] = [];
    private var origin: int[] = [];
    private var isAdded: bool[] = [];       // cette addition est maintenant faite en deux fois
    private var hasLoop: bool = false;
    private var isAside: bool[] = [];       // ce qui arrête le programme quand une addition va trop loin
    private var ending: Ins[] = [];         // l'un de ces arrêts
    private var isSure: bool? = null;       // les additions à refaire regardent-elles si elles vont trop loin ? null : pas encore vu
    private let aside: Ins[] = [];          // le code écrit à l'écart de la fonction
    private var depth: int = 1;

    method(bool) run() {
        if (r.stacked > 0 || r.code.any(x => isSlot(x.a) || x.step is Return or CallC && x.n > 0)) { return false; }
        code = r.code;
        labels = [-1; r.depths.length];
        for (let i, x in code) { if (x.step is Label) { labels[x.n] = i; if (r.depths[x.n] > 0) { hasLoop = true; } } }
        isAside = [false; code.length];
        for (let i in 0..<code.length) {
            if (!isCheck(i)) { continue; }
            var k = labels[code[i].c];
            while (k >= 0 && k < code.length && !isAside[k]) { isAside[k] = true; if (code[k].step is Stop) { break; } k++; }
        }
        let rests: Ins[]?[] = [null; code.length];
        var hasLast = false; var hasRest = false;
        for (let i, x in code) {
            if (!(x.step is Call) || x.n != id) { continue; }
            let rest = if (i < r.coldAt) afterCall(i) else null;
            if (rest == null) { continue; }
            rests[i] = rest;
            hasLast = true;
            if (rest.length > 0) { hasRest = true; }
        }
        if (!hasLast) { return false; }
        survey();
        if (kind is No) {
            levels = choose(rests);
            if (levels == 0) { return false; }
        }
        deepen(rests);
        turns = r.register();
        if (hasRest) { sum = r.register(); if (isSure ?? false) { laps = r.register(); } }
        r.depths.push(1);
        let start = r.depths.length - 1;
        let main: Ins[] = []; let cold: Ins[] = [];
        if (kind is No) { main.push(Ins { step: Step.Number, to: turns, n: TURNS }); } else { r.params.push(turns); }
        for (let v in [sum, laps]) { if (v >= 0) { if (kind is SameSum) { r.params.push(v); } else { main.push(Ins { step: Step.Number, to: v, n: 0 }); } } }
        main.push(Ins { step: Step.Label, n: start });
        isAdded = [false; code.length];
        let all: Ins[][] = [];
        for (let i, x in code) {
            if (x.step is Label) { depth = r.depths[x.n]; }
            let adds: Ins[] = [];
            if (let rest = rests[i]) {
                for (let y in rest) {
                    if (y.step is Number) { adds.push(y); }
                    else if (y.b == NONE) { addCounted(adds, y with { to: sum, a: sum }); }
                    else { addTo(adds, y.b, isStraight(i, y.b)); }
                }
            }
            all.push(adds);
        }
        for (let i, x in code) {
            if (isAdded[i]) { continue; }
            let out = if (i < r.coldAt) main else cold;
            if (x.step is Label) { depth = r.depths[x.n]; }
            if (rests[i] == null) {
                if (hasRest && x.step is Return) { giveBack(out, x.a); } else { out.push(x); }
                continue;
            }
            out.pushAll(all[i]);
            r.depths.push(-1);
            let real = r.depths.length - 1;
            out.push(Ins { step: Step.Subtract, to: turns, a: turns, n: 1 });
            out.push(Ins { step: Step.Branch, a: turns, n: 0, c: real, test: Test.Less });
            cold.push(Ins { step: Step.Label, n: real });
            let result = if (x.to >= 0) r.register(r.reals[x.to]) else NONE;
            cold.push(x with { to: result });
            if (hasRest) { giveBack(cold, result); } else { cold.push(Ins { step: Step.Return, a: result }); }
            // Toutes les valeurs sont prêtes avant de changer la première.
            let news = r.lists[x.c].map(v => r.register(r.reals[v]));
            for (let k, v in r.lists[x.c]) { out.push(Ins { step: Step.Copy, to: news[k], a: v }); }
            for (let k, v in news) { out.push(Ins { step: Step.Copy, to: r.params[k], a: v }); }
            out.push(Ins { step: Step.Jump, n: start });
        }
        r.setCode(main, cold + aside);
        return true;
    }

    // Combien de fois recopier ensuite cette fonction en elle-même, ou 0 s'il vaut mieux ne rien changer. Mesuré sur 34 récursions : chaque copie
    // est une boucle dans l'autre, et ce qui sert encore après l'appel occupe un registre par boucle.
    private method(int) choose(rests: Ins[]?[]) {
        var first = -1;
        let isResult = [false; r.reals.length]; let isLoaded = [false; r.reals.length];     // calculé d'après un tel appel, ou lu en mémoire
        var isInner = false; var isWalk = false;
        for (let i in 0..<min(r.coldAt, code.length)) {
            let x = code[i];
            if (x.step is Call && x.n == id) {
                if (rests[i] == null && first < 0) { first = i; }
                if (r.lists[x.c].any(v => isResult[v])) { isInner = true; }
                if (rests[i] != null && r.lists[x.c].any(v => isLoaded[v])) { isWalk = true; }
                if (x.to >= 0) { isResult[x.to] = true; }
            } else if (x.to >= 0) {
                let inputs = [x.a, x.b, if (readsThird(x.step)) x.c else NONE];
                if (inputs.any(v => v >= 0 && isResult[v])) { isResult[x.to] = true; }
                if (x.step is Load || inputs.any(v => v >= 0 && isLoaded[v])) { isLoaded[x.to] = true; }
            }
        }
        if (first < 0) { return 1; }            // rien d'autre à recopier
        if (hasLoop) { return 0; }              // l'appel ne coûte rien à côté d'elle
        if (isInner || !isSmall) { return 5; }
        let isBefore = [false; r.reals.length]; let isKept = [false; r.reals.length];
        for (let p in r.params) { isBefore[p] = true; }
        for (let i in 0..<first) { if (code[i].to >= 0 && r.numbers[code[i].to] == null) { isBefore[code[i].to] = true; } }
        for (let i in first + 1..<code.length) { if (code[i].to >= 0) { isBefore[code[i].to] = false; } }      // remplie de nouveau
        for (let i in first + 1..<code.length) {
            let x = code[i];
            if (isAside[i]) { continue; }
            for (let v in [x.a, x.b, if (readsThird(x.step)) x.c else NONE]) { if (v >= 0 && isBefore[v]) { isKept[v] = true; } }
            if (hasList(x.step)) { for (let v in r.lists[x.c]) { if (isBefore[v]) { isKept[v] = true; } } }
        }
        let kept = isKept.filter(x => x).length;
        return if (isWalk || kept > 2) 0 else 4 - max(kept, 1);
    }

    // Seul ce qui mène à l'un de ces appels fait partie de la boucle.
    private method deepen(rests: Ins[]?[]) {
        let isInside = [false; code.length + 1];
        var isMore = true;
        while (isMore) {
            isMore = false;
            for (let i in code.length - 1..0 by -1) {
                let x = code[i];
                let isIn = rests[i] != null || !(x.step is Jump or Return or Stop) && isInside[i + 1] || x.step is Jump && isInside[labels[x.n]]
                    || x.step is Branch or BranchReal or CountDown && isInside[labels[x.c]];
                if (isIn != isInside[i]) { isInside[i] = isIn; isMore = true; }
            }
        }
        for (let l, at in labels) { if (at >= 0 && isInside[at] && r.depths[l] >= 0) { r.depths[l]++; } }
    }

    // Renvoie cette valeur, avec tout ce qu'il fallait y ajouter.
    private method giveBack(out: Ins[], value: int) {
        if (kind is SameSum) {
            addCounted(out, Ins { step: Step.Add, to: sum, a: sum, b: value });
            out.push(Ins { step: Step.Return });
            return;
        }
        if (laps != NONE) {
            addCounted(out, Ins { step: Step.Add, to: sum, a: sum, b: value });
            r.depths.push(-1);
            let label = r.depths.length - 1;
            out.push(Ins { step: Step.Branch, test: Test.NotEqual, a: laps, n: 0, c: label });
            out.push(Ins { step: Step.Return, a: sum });
            writeEnding(label);
            return;
        }
        let all = r.register();
        out.push(Ins { step: Step.Add, to: all, a: value, b: sum });
        out.push(Ins { step: Step.Return, a: all });
    }

    // Ajoute à la somme, et compte le tour si elle en fait un.
    private method addCounted(out: Ins[], add: Ins) {
        if (laps == NONE) { out.push(add); return; }
        r.depths.push(-1);
        let far = r.depths.length - 1;
        r.depths.push(depth);
        let after = r.depths.length - 1;
        out.push(Ins { step: Step.Branch, test: Test.AddOver, a: sum, b: add.b, n: add.n, c: far });
        out.push(add);
        out.push(Ins { step: Step.Label, n: after });
        aside.push(Ins { step: Step.Label, n: far });
        if (add.b == NONE) { aside.push(Ins { step: Step.Add, to: laps, a: laps, n: if (add.n < 0) -1 else 1 }); }
        else {      // 1, ou -1 si ce nombre est négatif
            let sign = r.register(); let one = r.register();
            aside.push(Ins { step: Step.ShiftRight, to: sign, a: add.b, n: 63 });
            aside.push(Ins { step: Step.Or, to: one, a: sign, n: 1 });
            aside.push(Ins { step: Step.Add, to: laps, a: laps, b: one });
        }
        aside.push(add);
        aside.push(Ins { step: Step.Jump, n: after });
    }

    // Arrête le programme : la somme a fait des tours de trop. C'est l'arrêt d'une des additions, sans ses deux nombres, qui n'existent plus.
    private method writeEnding(label: int) {
        aside.push(Ins { step: Step.Label, n: label });
        for (let x in ending) {
            if (!(x.step is Call)) { aside.push(x); continue; }
            let none = r.number(0);
            aside.push(Ins { step: Step.Number, to: none, n: 0 });
            r.lists.push([laps, laps, none, r.lists[x.c].last()]);
            aside.push(x with { c: r.lists.length - 1 });
        }
    }

    // L'addition qui suit demande-t-elle d'abord si elle va trop loin ?
    private method(bool) isCheck(i: int) {
        return code[i].step is Branch && code[i].test is AddOver && i + 1 < code.length && code[i + 1].step is Add && isSameWork(code[i], code[i + 1]);
    }
    // Retient l'arrêt de cette addition ; renvoie false s'il n'a pas la forme attendue.
    private method(bool) learnEnding(check: Ins) {
        if (ending.length > 0) { return true; }
        let all: Ins[] = [];
        for (let k in labels[check.c] + 1..<code.length) {
            let x = code[k];
            match (x.step) {
                Nothing => {}
                Number, Address => all.push(x);
                Call => { if (r.lists[x.c].length != 4) { return false; } all.push(x); }
                Stop => { all.push(x); ending = all; return all.any(y => y.step is Call); }
                else => { return false; }
            }
        }
        return false;
    }

    private method survey() {
        count = [0; r.reals.length]; reads = [0; r.reals.length]; origin = [-1; r.reals.length];
        for (let p in r.params) { count[p]++; }
        for (let i, x in code) {
            if (x.to >= 0) { count[x.to]++; origin[x.to] = i; }
            if (isAside[i] || isCheck(i)) { continue; }
            if (x.a >= 0) { reads[x.a]++; }
            if (x.b >= 0) { reads[x.b]++; }
            if (readsThird(x.step)) { reads[x.c]++; }
            if (hasList(x.step)) { for (let v in r.lists[x.c]) { reads[v]++; } }
        }
    }

    // Cette valeur est-elle lue tout droit après cet appel ? Sinon, ce qui la lit sert aussi à qui n'est pas passé par là.
    private method(bool) isStraight(call: int, v: int) {
        for (let i in call + 1..<code.length) {
            let x = code[i];
            if (x.a == v || x.b == v) { return true; }
            if (x.step is Label or Jump) { return false; }
        }
        return false;
    }

    // Ajoute cette valeur à la somme. Si elle est elle-même une addition qui ne sert qu'à cela, ses deux côtés le sont l'un après l'autre : le
    // résultat d'un premier appel va ainsi tout droit dans la somme.
    private method addTo(out: Ins[], v: int, isStraight: bool) {
        let from = if (isStraight && v < origin.length && count[v] == 1) origin[v] else -1;
        if (from >= 0 && !hasLoop && reads[v] == 1 && from < r.coldAt) {
            let y = code[from];
            if ((laps == NONE || from > 0 && isCheck(from - 1)) && y.step is Add && y.scale == 1 && y.a >= 0 && count[y.a] == 1 && (y.b == NONE || y.b >= 0 && count[y.b] == 1)) {
                isAdded[from] = true;
                if (laps != NONE) { isAdded[from - 1] = true; }
                addTo(out, y.a, true);
                if (y.b >= 0) { addTo(out, y.b, true); } else { addCounted(out, y with { to: sum, a: sum }); }
                return;
            }
        }
        addCounted(out, Ins { step: Step.Add, to: sum, a: sum, b: v });
    }

    // Les additions qui suivent cet appel, s'il ne reste ensuite qu'à renvoyer le résultat ; sinon null. a : le résultat de l'appel, ou ce que l'on en a fait.
    private method(Ins[]?) afterCall(from: int) {
        var value = code[from].to;
        let all: Ins[] = [];
        // Les additions vont se faire avant l'appel : rien de ce qu'elles ajoutent ne peut dépendre de lui. Un nombre rangé après lui est recopié avant.
        let late = [value];
        let numbers: Ins[int] = [];
        var at = from + 1;
        var hasCheck = false;
        for (let _ in 1..30) {
            if (at >= code.length) { return null; }
            let x = code[at];
            at++;
            match (x.step) {
                Nothing, Label => {}
                Branch => {
                    if (!isCheck(at - 1) || !learnEnding(x)) { return null; }
                    hasCheck = true;
                }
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
                    if (late.contains(other) || isSure != null && isSure != hasCheck) { return null; }      // toutes, ou aucune
                    isSure = hasCheck;
                    hasCheck = false;
                    let number = numbers[other];
                    if (number != null) {
                        let ready = r.register();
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
}
