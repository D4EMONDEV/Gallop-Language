// Une fonction dont le dernier geste est de s'appeler elle-même recommence à son début au lieu de s'appeler.
//
// `return somme(n - 1, total + n);` : elle n'a plus rien à faire après cet appel. `return 1 + longueur(n.suite);` : elle garde de côté ce qu'il
// faudra ajouter. `return fib(n - 1) + fib(n - 2);` aussi, pour le second appel ; m_optimize.gp fait ensuite le premier sur place. Mais pas entre
// nombres à virgule, où l'ordre des additions change le résultat.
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
    private var code: Ins[] = [];
    private var labels: int[] = [];
    private var count: int[] = [];  // combien d'instructions remplissent chaque registre, et combien le lisent
    private var reads: int[] = [];
    private var origin: int[] = [];
    private var isAdded: bool[] = [];       // cette addition est maintenant faite en deux fois
    private var hasLoop: bool = false;

    method(bool) run() {
        if (r.stacked > 0 || r.code.any(x => isSlot(x.a) || (x.step is Return || x.step is CallC) && x.n > 0)) { return false; }
        code = r.code;
        labels = [-1; r.depths.length];
        for (let i, x in code) { if (x.step is Label) { labels[x.n] = i; if (r.depths[x.n] > 0) { hasLoop = true; } } }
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
        if (hasRest) { sum = r.register(); }
        r.depths.push(1);
        let start = r.depths.length - 1;
        let main: Ins[] = []; let cold: Ins[] = [];
        if (kind is No) { main.push(Ins { step: Step.Number, to: turns, n: TURNS }); } else { r.params.push(turns); }
        if (hasRest) { if (kind is SameSum) { r.params.push(sum); } else { main.push(Ins { step: Step.Number, to: sum, n: 0 }); } }
        main.push(Ins { step: Step.Label, n: start });
        isAdded = [false; code.length];
        let all: Ins[][] = [];
        for (let i, x in code) {
            let adds: Ins[] = [];
            if (let rest = rests[i]) {
                for (let y in rest) {
                    if (y.step is Number) { adds.push(y); }
                    else if (y.b == NONE) { adds.push(y with { to: sum, a: sum }); }
                    else { addTo(adds, y.b, isStraight(i, y.b)); }
                }
            }
            all.push(adds);
        }
        for (let i, x in code) {
            if (isAdded[i]) { continue; }
            let out = if (i < r.coldAt) main else cold;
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
        r.setCode(main, cold);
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
                let isIn = rests[i] != null || !(x.step is Jump || x.step is Return || x.step is Stop) && isInside[i + 1] || x.step is Jump && isInside[labels[x.n]]
                    || (x.step is Branch || x.step is BranchReal || x.step is CountDown) && isInside[labels[x.c]];
                if (isIn != isInside[i]) { isInside[i] = isIn; isMore = true; }
            }
        }
        for (let l, at in labels) { if (at >= 0 && isInside[at] && r.depths[l] >= 0) { r.depths[l]++; } }
    }

    // Renvoie cette valeur, avec tout ce qu'il fallait y ajouter.
    private method giveBack(out: Ins[], value: int) {
        if (kind is SameSum) {
            out.push(Ins { step: Step.Add, to: sum, a: sum, b: value });
            out.push(Ins { step: Step.Return });
            return;
        }
        let all = r.register();
        out.push(Ins { step: Step.Add, to: all, a: value, b: sum });
        out.push(Ins { step: Step.Return, a: all });
    }

    private method survey() {
        count = [0; r.reals.length]; reads = [0; r.reals.length]; origin = [-1; r.reals.length];
        for (let p in r.params) { count[p]++; }
        for (let i, x in code) {
            if (x.to >= 0) { count[x.to]++; origin[x.to] = i; }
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
            if (x.step is Label || x.step is Jump) { return false; }
        }
        return false;
    }

    // Ajoute cette valeur à la somme. Si elle est elle-même une addition qui ne sert qu'à cela, ses deux côtés le sont l'un après l'autre : le
    // résultat d'un premier appel va ainsi tout droit dans la somme.
    private method addTo(out: Ins[], v: int, isStraight: bool) {
        let from = if (isStraight && v < origin.length && count[v] == 1) origin[v] else -1;
        if (from >= 0 && !hasLoop && reads[v] == 1 && from < r.coldAt) {
            let y = code[from];
            if (y.step is Add && y.scale == 1 && y.a >= 0 && count[y.a] == 1 && (y.b == NONE || y.b >= 0 && count[y.b] == 1)) {
                isAdded[from] = true;
                addTo(out, y.a, true);
                if (y.b >= 0) { addTo(out, y.b, true); } else { out.push(y with { to: sum, a: sum }); }
                return;
            }
        }
        out.push(Ins { step: Step.Add, to: sum, a: sum, b: v });
    }

    // Les additions qui suivent cet appel, s'il ne reste ensuite qu'à renvoyer le résultat ; sinon null. a : le résultat de l'appel, ou ce que l'on en a fait.
    private method(Ins[]?) afterCall(from: int) {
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
