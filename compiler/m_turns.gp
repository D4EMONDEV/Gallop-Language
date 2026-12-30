// Écrit l'un après l'autre les tours d'une petite boucle dont le nombre est connu d'avance, comme `for (let a in -1..1)`.
//
// Il n'y a plus ni compteur ni test, et la variable de la boucle est alors un nombre connu dans chaque copie : ce qui en dépend se calcule pendant la
// compilation, et ce que deux tours ont en commun ne se fait qu'une fois.
//
// La boucle de départ reste après les copies : le dernier tour y mène s'il ne la quitte pas. Chaque copie fait donc exactement ce que faisait un tour,
// et compter mal les tours ne changerait jamais ce que donne le programme. Quand le compte est bon, plus rien ne mène à la boucle, qui disparaît.
//
// La plus petite d'abord : une fois écrite, celle qui l'entoure est peut-être assez petite à son tour. Voir finish, dans m_optimize.gp.
import m_ir;
import m_loops;
import m_registers;

private let MOST_TURNS = 9;
private let IN_PAIRS = 8;           // à partir de là, une boucle sur des nombres à virgule gagne plus à aller deux par deux : voir m_pairs.gp
private let LONG = 400;             // au plus, pour tous les tours ensemble, sans ce qui sert rarement
private let TOO_LONG = 6000;         // et pour toute la fonction
private let MOST_BLOCKS = 60;       // au-delà, la boucle est bien trop grande

// Ce que l'on sait d'une boucle à écrire tour par tour.
private struct Turns { counter: int; first: int; step: int; count: int; }

class Unroller {
    let r: Routine;
    let isReader: bool[];
    let isOnce: bool;                       // la fonction ne se fait qu'une fois : ses boucles qui ne sont dans aucune autre n'y gagnent rien
    private var plan: Plan? = null;
    private var blocks: CodeBlock[] = [];
    private var count: int[] = [];          // combien d'instructions remplissent chaque registre, dans toute la fonction
    private var reads: int[] = [];          // et combien le lisent
    private let cold: Ins[] = [];

    // Renvoie false s'il n'y avait rien à changer.
    method(bool) run() {
        if (r.code.length > TOO_LONG || !hasSmall()) { return false; }
        let plan = Plan { r: r, isReader: isReader };
        plan.prepare();
        if (!plan.hasLoop) { return false; }
        this.plan = plan;
        blocks = plan.blocks;
        count = [0; r.reals.length];
        for (let p in r.params) { count[p]++; }
        for (let x in r.code) { if (x.to >= 0) { count[x.to]++; } }
        reads = countReads(r);
        var isFound = false;
        for (let h in 1..<blocks.length) {
            if (!blocks[h - 1].isGate) { continue; }
            let body = plan.bodyOf(h);
            if (body.length == 0 || body.length > MOST_BLOCKS || !isPlain(h, body)) { continue; }
            let turns = turnsOf(h, body) ?? continue;
            if (turns.count * lengthOf(body) > LONG) { continue; }
            if (turns.count >= IN_PAIRS && body.length == 1 && blocks[h].code.any(x => x.step is Store && r.reals[x.c])) { continue; }
            write(h, body, turns);
            isFound = true;
        }
        if (!isFound) { return false; }
        blocks.push(CodeBlock { isCold: true, code: cold });
        plan.write();
        return true;
    }

    // Une comparaison avec un petit nombre, qui peut finir une telle boucle : sans elle, inutile de chercher.
    private method(bool) hasSmall() {
        var hasLabel = false;
        for (let i, x in r.code) {
            if (i >= r.coldAt) { break; }
            if (x.step is Label && r.depths[x.n] > (if (isOnce) 1 else 0)) { hasLabel = true; }
            if (hasLabel && x.step is Branch && x.b == NONE && x.a >= 0 && r.numbers[x.a] == null) { return true; }
        }
        return false;
    }

    private method(int) lengthOf(body: int[]) {
        var n = 0;
        for (let b in body) { if (!blocks[b].isCold) { for (let x in blocks[b].code) { if (!(x.step is Label or Nothing or Number or Copy)) { n++; } } } }
        return n;
    }

    // Aucune autre boucle dedans, et aucun appel : à côté du sien, le temps d'un tour ne compte pas.
    private method(bool) isPlain(h: int, body: int[]) {
        let depth = if (blocks[h].code[0].step is Label) r.depths[blocks[h].code[0].n] else 0;
        if (depth < 1 || isOnce && depth < 2) { return false; }
        for (let b in body) {
            if (b < h) { return false; }
            for (let n in blocks[b].next) { if (n != h && blocks[n].mark == h && blocks[n].rank <= blocks[b].rank) { return false; } }
            if (!blocks[b].isCold && blocks[b].code.any(x => hasList(x.step) || x.step is Mark)) { return false; }
        }
        return true;
    }

    // --- Compter les tours ---

    private method(Turns?) turnsOf(h: int, body: int[]) {
        let backs = plan!.backsOf(h);
        var last = backs[0];
        for (let b in backs) { last = plan!.meet(last, b); }
        let path = [last];                          // les blocs par lesquels passe chaque tour, en remontant
        while (path.last() != h) { path.push(blocks[path.last()].above); }
        for (let b in path) {
            for (let i, x in blocks[b].code) {
                if (!(x.step is Add) || x.to != x.a || x.b != NONE || x.scale != 1 || x.n == 0 || x.to < 0) { continue; }
                if (body.any(o => blocks[o].code.any(y => y.to == x.to && (y.step != x.step || y.a != x.a || y.n != x.n || o != b)))) { continue; }
                if (blocks[b].code.filter(y => y.to == x.to).length != 1) { continue; }
                let first = numberAt(h, x.to) ?? continue;
                if (!isModest(first) || !isModest(x.n)) { continue; }
                let turns = countTurns(Turns { counter: x.to, first: first, step: x.n, count: 0 }, body, path, b, i);
                if (turns != null) { return turns; }
            }
        }
        return null;
    }

    // Le nombre que contient ce registre en entrant dans la boucle.
    private method(int?) numberAt(h: int, v: int) {
        var b = h - 1;
        for (let _ in 1..12) {
            for (let i in blocks[b].code.length - 1..0 by -1) {
                let x = blocks[b].code[i];
                if (x.to == v) { return if (x.step is Number) x.n else if (x.step is Copy && x.a >= 0) r.numbers[x.a] else null; }
            }
            let before = blocks[b].before.filter(p => blocks[p].rank >= 0);
            if (before.length != 1 || before[0] == b) { return null; }
            b = before[0];
        }
        return null;
    }

    // `at` et `from` : où le compteur avance. Un test que fait chaque tour, et qui quitte la boucle, dit combien il y en a.
    private method(Turns?) countTurns(t: Turns, body: int[], path: int[], at: int, from: int) {
        var least: int? = null;
        for (let k, b in path) {
            if (blocks[b].code.length == 0) { continue; }
            let x = blocks[b].code.last();
            if (!(x.step is Branch) || x.a != t.counter || x.b != NONE || isOver(x.test)) { continue; }
            let out = plan!.places[x.c];
            let isOut = !body.contains(out);
            let isNextOut = !body.contains(b + 1);
            if (isOut == isNextOut) { continue; }
            // Avant ou après que le compteur a avancé ?
            let isAfter = if (b == at) blocks[b].code.length - 1 > from else k < path.indexOf(at)!;
            for (let n in 0..<MOST_TURNS) {
                let value = t.first + t.step * (if (isAfter) n + 1 else n);
                if (isSo(x.test, value, x.n) == isOut) { least = min(least ?? n + 1, n + 1); break; }
            }
        }
        return if (let n = least) t with { count: n } else null;
    }

    // --- Écrire les tours ---

    private var labels: int[int] = [];          // les étiquettes de la copie que l'on écrit
    private var news: int[int] = [];            // ses registres
    private var own: bool[int] = [];            // ceux qui ne servent qu'à l'intérieur d'un tour
    private var endings: int[] = [];            // les blocs qui arrêtent le programme, où mène la boucle

    private method write(h: int, body: int[], t: Turns) {
        endings = [];
        let place = blockOfStep(body, t);
        let isAhead: bool[int] = [];            // on y arrive une fois que le compteur a avancé
        let sides: int[int] = [];               // pour un arrêt : 1, on y va avant ; 2, après ; 3, les deux
        for (let b in body) {
            isAhead[b] = b != place && isUnder(b, place);
            var side = if (isAhead[b]!) 2 else 1;
            for (let x in blocks[b].code) {
                if (x.to == t.counter) { side = 2; }
                if (!isBranch(x.step) || !plan!.isEnding[x.c]) { continue; }
                for (let e in plan!.endingFrom(x.c)) {
                    if (!endings.contains(e)) { endings.push(e); }
                    sides[e] = (sides[e] ?? 0) | side;
                }
            }
        }
        findOwn(h, body, t.counter);
        // Chaque bloc a besoin d'une étiquette, pour que l'on puisse y aller d'une copie.
        let all = body.copy();
        all.sort();
        for (let b in all) { nameOf(b); if (b + 1 < blocks.length) { nameOf(b + 1); } }
        let out = blocks[h - 1].code;
        let head = nameOf(h);
        var top = head;
        for (let n in 0..<t.count) {
            news = [];
            for (let v in own.keys()) { news[v] = twinOf(v); }
            let value = numberIn(t.first + t.step * n);
            let more = numberIn(t.first + t.step * (n + 1));
            labels = [];
            for (let b in all) { rename(b, -1); }
            for (let e in endings) { rename(e, 0); }
            if (n > 0) { labels[head] = top; }
            let next = label(r.depths[head] - 1);           // le tour suivant
            top = next;
            let start = labels[head]!;
            let into = if (n + 1 == t.count) head else next;
            for (let k, b in all) {
                let to = if (blocks[b].isCold) cold else out;
                var now = if (isAhead[b] == true) more else value;
                for (let x in blocks[b].code) {
                    if (x.step is Nothing) { continue; }
                    if (x.step is Label && x.n == head) {
                        to.push(x with { n: start });
                        for (let v in [value, more]) { to.push(Ins { step: Step.Number, to: v, n: r.numbers[v]! }); }
                        continue;
                    }
                    if (b == place && x.step is Add && x.to == t.counter && x.a == t.counter) {
                        to.push(Ins { step: Step.Number, to: t.counter, n: r.numbers[more]! });
                        now = more;
                        continue;
                    }
                    to.push(copy(x, t.counter, now, head, into));
                }
                let last = if (blocks[b].code.length > 0) blocks[b].code.last() else Ins { step: Step.Nothing };
                if (last.step is Jump or Return or Stop) { continue; }
                // La suite n'est pas toujours le bloc d'après.
                if (k + 1 < all.length && all[k + 1] == b + 1 && blocks[b].isCold == blocks[b + 1].isCold && b + 1 != h) { continue; }
                let after = nameOf(b + 1);
                to.push(Ins { step: Step.Jump, n: if (after == head) into else labels[after] ?? after });
            }
            for (let e in endings) {
                let now = match (sides[e]!) { 1 => value; 2 => more; else => t.counter; };
                for (let x in blocks[e].code) { if (!(x.step is Nothing)) { cold.push(copy(x, t.counter, now, head, into)); } }
            }
        }
    }

    // Une copie de cette instruction. Le compteur y est un nombre connu.
    private method(Ins) copy(old: Ins, counter: int, value: int, head: int, next: int) {
        let to = (v: int) => if (v == counter) value else if (v >= 0) news[v] ?? v else v;
        let go = (l: int) => if (l == head) next else labels[l] ?? l;
        var x = old;
        x.a = to(x.a);
        x.b = to(x.b);
        if (readsThird(x.step)) { x.c = to(x.c); }
        if (hasList(x.step)) { r.lists.push(r.lists[x.c].map(to)); x.c = r.lists.length - 1; }
        if (x.to >= 0) { x.to = news[x.to] ?? x.to; }
        if (x.step is Label) { x.n = labels[x.n] ?? x.n; } else if (x.step is Jump) { x.n = go(x.n); } else if (isBranch(x.step)) { x.c = go(x.c); }
        return x;
    }
    private method(int) twinOf(v: int) {
        r.reals.push(r.reals[v]);
        r.numbers.push(r.numbers[v]);
        return r.reals.length - 1;
    }
    private method(int) numberIn(n: int) {
        let v = r.register();
        r.numbers[v] = n;
        return v;
    }
    private method(int) label(depth: int) { r.depths.push(max(depth, 0)); return r.depths.length - 1; }

    // L'étiquette par laquelle commence ce bloc.
    private method(int) nameOf(b: int) {
        let code = blocks[b].code;
        if (code.length > 0 && code[0].step is Label) { return code[0].n; }
        r.depths.push(if (blocks[b].isCold) -1 else depthAt(b));
        code.insert(0, Ins { step: Step.Label, n: r.depths.length - 1 });
        return r.depths.length - 1;
    }
    private method(int) depthAt(b: int) {
        for (let k in b - 1..0 by -1) {
            for (let i in blocks[k].code.length - 1..0 by -1) { if (blocks[k].code[i].step is Label) { return r.depths[blocks[k].code[i].n]; } }
        }
        return 0;
    }
    private method rename(b: int, more: int) {
        for (let x in blocks[b].code) {
            if (x.step is Label) { r.depths.push(if (r.depths[x.n] < 0) -1 else max(r.depths[x.n] + more, 0)); labels[x.n] = r.depths.length - 1; }
        }
    }

    private method(int) blockOfStep(body: int[], t: Turns) {
        for (let b in body) { if (blocks[b].code.any(x => x.to == t.counter)) { return b; } }
        return body[0];
    }
    // Faut-il passer par `top` pour arriver à ce bloc ?
    private method(bool) isUnder(b: int, top: int) {
        var x = b;
        while (blocks[x].rank > blocks[top].rank) { x = blocks[x].above; }
        return x == top;
    }

    // Un registre qui n'est lu et rempli que dans la boucle, et jamais lu dans un tour avant d'y être rempli : chaque copie a le sien.
    private method findOwn(h: int, body: int[], counter: int) {
        own = [];
        let fills: int[int] = []; let uses: int[int] = [];
        let look = (b: int) => {
            for (let x in blocks[b].code) {
                if (x.to >= 0) { (fills[x.to] ?? 0) += 1; }
                eachRead(r, x, v => { (uses[v] ?? 0) += 1; });
            }
        };
        for (let b in body) { look(b); }
        for (let e in endings) { look(e); }
        for (let v, n in fills) { if (v != counter && n == count[v] && (uses[v] ?? 0) == reads[v]) { own[v] = true; } }
        // Ce que lit un tour avant de l'avoir rempli, en partant de la fin de chaque bloc.
        let early: bool[int][int] = [];
        let back = (b: int, open: bool[int]) => {
            for (let i in blocks[b].code.length - 1..0 by -1) {
                let x = blocks[b].code[i];
                if (x.to >= 0) { open.remove(x.to); }
                eachRead(r, x, v => { if (own[v] == true) { open[v] = true; } });
                if (isBranch(x.step) && plan!.isEnding[x.c]) { for (let e in plan!.endingFrom(x.c)) { for (let v in (early[e] ?? []).keys()) { open[v] = true; } } }
            }
            early[b] = open;
        };
        for (let e in endings) { back(e, []); }
        let order = body.copy();
        order.sortDownBy(b => blocks[b].rank);
        for (let b in order) {
            let open: bool[int] = [];
            for (let n in blocks[b].next) { if (n != h) { if (let all = early[n]) { for (let v in all.keys()) { open[v] = true; } } } }
            back(b, open);
        }
        for (let v in early[h]!.keys()) { own.remove(v); }
    }
}
