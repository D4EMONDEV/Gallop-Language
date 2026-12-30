// Retire les vérifications qui ne servent à rien : celles des calculs dont le résultat tient à coup sûr dans un int.
//
// Dans `image[(j - 1) * largeur + i]`, rien ne peut dépasser si l'on sait entre quels nombres restent `j`, `largeur` et `i`. Pour chaque
// vérification, on remonte donc jusqu'à ce qui donne ses deux nombres : d'autres calculs, une boucle, les arguments de tous les appels de la
// méthode, ce que renvoie une autre. Chacun devient un « maillon ». En chemin, on retient ce que disent les tests par lesquels il a fallu passer :
// après `if (n < 81)`, n vaut 80 au plus, et un indice déjà vérifié est plus petit que la longueur du tableau.
//
// Les limites partent de rien, et s'écartent jusqu'à ce que plus aucun maillon ne change. Celui d'une boucle s'écarterait sans fin : au bout de
// quelques tours, il saute à la limite suivante de STEPS. Trois derniers passages resserrent ce qui a sauté trop loin.
//
// Deux choses se savent sans compter les tours. Un nombre qui part de moins de 2^60 et n'avance que de 4 au plus à la fois n'atteint pas 2^61 :
// à cinq milliards de tours par seconde, il lui faudrait près de deux ans. Et dans `for (let i in 1..n)`, i ne dépasse jamais n, même si la
// boucle s'arrête par « différent de n + 1 ».
//
// Une variable qui change n'a pas les mêmes limites partout. Chaque endroit qui la remplit a donc son maillon, et là où deux chemins se
// rejoignent, un autre réunit ce qui vient de chacun.
//
// Au moindre doute, un maillon va du plus petit int au plus grand, et la vérification reste.
import m_ir;
import m_layout;
import m_loops;

private let LEAST = 1 << 63;
private let MOST = ~(1 << 63);
private let LONGEST = 1 << 48;          // une mémoire n'a pas plus d'octets, et un tableau pas plus d'éléments
private let STEPS = [0, 255, 65535, 0x7FFFFFFF, 1 << 48, 1 << 61];
private let FREE_CHANGES = 3;           // avant de sauter
private let MOST_CHANGES = 60;          // au-delà, on ne cherche plus
private let MOST_CALLS = 60;            // une méthode appelée de plus d'endroits peut recevoir n'importe quoi
private let MOST_FACTS = 6;             // ce que l'on retient sur un nombre à un endroit
private let MOST_READ = 1_000_000;      // d'un tableau constant, au-delà, on ne regarde pas les nombres
private let MOST_CLIMBS = 60;           // de combien de blocs on remonte pour le trouver
private let START_LIMIT = 1 << 60;      // d'où peut partir un nombre qui n'avance que peu à peu
private let SLOW = 4;                   // de combien, au plus
private let SLOW_LIMIT = 1 << 61;       // et ce qu'il n'atteint jamais

// Du plus petit au plus grand, compris ; vide si `low` est plus grand.
struct Extent {
    low: int;
    high: int;

    method(bool) isEmpty() { return low > high; }
    method(Extent) joined(o: Extent) {
        return if (isEmpty()) o else if (o.isEmpty()) Extent { low: low, high: high } else Extent { low: min(low, o.low), high: max(high, o.high) };
    }
}
private method(Extent) from(low: int, high: int) { return Extent { low: low, high: high }; }
private method(Extent) nothing() { return from(1, 0); }
private method(Extent) anything() { return from(LEAST, MOST); }

// Ce que donne ce calcul entre deux nombres de ces étendues. Vérifié, il s'arrête aux limites d'un int ; sinon, il peut les dépasser, et donner n'importe quoi.
method(Extent) extentOf(step: Step, a: Extent, b: Extent, isChecked: bool) {
    if (a.isEmpty() || b.isEmpty()) { return nothing(); }
    match (step) {
        Add => return between(step, [a.low, b.low, a.high, b.high], isChecked);
        Subtract => return between(step, [a.low, b.high, a.high, b.low], isChecked);
        Multiply => return between(step, [a.low, b.low, a.low, b.high, a.high, b.low, a.high, b.high], isChecked);
        ShiftLeft => return if (b.low == b.high && b.low >= 0 && b.low < 62) extentOf(Step.Multiply, a, from(1 << b.low, 1 << b.low), false) else anything();
        ShiftRight => {
            if (b.low == b.high) { return from(a.low >> (b.low & 63), a.high >> (b.low & 63)); }
            return from(min(a.low, 0), max(a.high, -1));
        }
        ShiftZero => {
            let by = b.low & 63;
            if (a.low >= 0) { return if (b.low == b.high) from(a.low >> by, a.high >> by) else from(0, a.high); }
            return if (b.low == b.high && by > 0) from(0, -1 >>> by) else anything();
        }
        And => {
            if (a.low < 0 && b.low < 0) { return anything(); }
            return from(0, if (a.low < 0) b.high else if (b.low < 0) a.high else min(a.high, b.high));
        }
        Or, Xor => {
            if (a.low < 0 || b.low < 0) { return anything(); }
            var ones = a.high | b.high;
            for (let k in [1, 2, 4, 8, 16, 32]) { ones |= ones >> k; }
            return from(if (step is Or) max(a.low, b.low) else 0, ones);
        }
        Divide => {
            if (b.low == b.high && b.low > 0) { return from(a.low / b.low, a.high / b.low); }
            if (b.low > 0) { return if (a.low >= 0) from(a.low / b.high, a.high / b.low) else from(a.low, max(a.high, 0)); }
            if (a.low == LEAST) { return anything(); }
            let far = max(-a.low, abs(a.high));
            return from(-far, far);
        }
        DivideWhole => return if (a.low >= 0 && b.low > 0) from(a.low / b.high, a.high / b.low) else if (b.low > 1) from(0, MOST) else anything();
        Modulo => {
            if (b.low == LEAST) { return anything(); }
            let far = max(abs(b.low), abs(b.high)) - 1;
            if (far < 0) { return anything(); }
            return from(if (a.low >= 0) 0 else max(a.low, -far), if (a.high <= 0) 0 else min(a.high, far));
        }
        ModuloWhole => return if (b.low <= 0) anything() else from(0, if (a.low >= 0) min(a.high, b.high - 1) else b.high - 1);
        Negate => return if (a.low == LEAST) anything() else from(-a.high, -a.low);
        Invert => return from(~a.high, ~a.low);
        else => return anything();
    }
}
// Les nombres vont par deux ; le plus petit et le plus grand résultat sont parmi eux.
private method(Extent) between(step: Step, pairs: int[], isChecked: bool) {
    var low = MOST; var high = LEAST;
    var isBeyond = false; var isBelow = false; var isAbove = false; var isInside = false;
    for (let k in 0..<pairs.length by 2) {
        let a = pairs[k]; let b = pairs[k + 1];
        if (isTooFar(step, a, b)) {
            isBeyond = true;
            if (match (step) { Add => a > 0; Subtract => a >= 0; else => a > 0 == b > 0; }) { isAbove = true; } else { isBelow = true; }
            continue;
        }
        let n = match (step) { Add => a + b; Subtract => a - b; else => a * b; };
        isInside = true;
        low = min(low, n); high = max(high, n);
    }
    if (!isBeyond) { return from(low, high); }
    if (!isChecked) { return anything(); }
    if (!isInside && isAbove != isBelow) { return nothing(); }            // il arrête toujours le programme
    return from(if (isBelow) LEAST else low, if (isAbove) MOST else high);
}

// Ce test est-il toujours faux ?
method(bool) isUseless(t: Test, a: Extent, b: Extent) {
    if (a.isEmpty() || b.isEmpty()) { return false; }       // le programme n'arrive jamais ici ; rien ne presse
    if (t is AboveEqual) { return a.low >= 0 && a.high < b.low; }
    let step = stepOf(t);
    let low = if (step is Subtract) b.high else b.low; let high = if (step is Subtract) b.low else b.high;
    return !isTooFar(step, a.low, low) && !isTooFar(step, a.high, high)
        && (!(step is Multiply) || !isTooFar(step, a.low, high) && !isTooFar(step, a.high, low));
}

// Ce que l'on sait d'un nombre à un endroit : ce test est vrai, avec n ou avec un autre maillon. `near` : ce que cet autre valait au moment du test,
// d'après les tests d'avant.
private struct Fact { test: Test; n: int; other: int; near: int; }

// Un maillon, et ce que l'on en sait là où l'on s'en sert : une partie de `facts`.
struct Source { link: int; first: int; end: int; }

private class ChainLink {
    let x: Ins;                         // le calcul ; Nothing : la réunion de ses sources
    let home: int = NONE;               // le bloc où il est rempli ; NONE : il en représente plusieurs, dont aucun test ne dit rien
    let sources: Source[] = [];         // a puis b, pour un calcul
    let users: int[] = [];              // ceux qui dépendent de lui
    var extent: Extent = nothing();
    var isChecked: bool = false;
    let isFixed: bool = false;          // ne dépend de personne
    var group: int = NONE;              // d'où part le nombre qui avance peu à peu dont il fait partie
    var ceiling: int = NONE;            // il ne dépasse jamais celui-ci
    let isNext: bool[] = [];            // celles de ses sources qui n'y changent alors rien
    var changes: int = 0;
    var isWaiting: bool = false;
}

// Une vérification à retirer, peut-être.
struct Doubt { view: int; at: int; a: Source; b: Source; }

// Ce qu'il faut savoir d'une fonction pour y remonter d'un nombre à celui dont il vient.
private class View {
    let id: int;
    let r: Routine;
    let plan: Plan;
    let count: int[];                   // 1 : ce registre a la même valeur partout où on le lit
    let only: int[] = [];               // le seul bloc qui mène à celui-ci, ou NONE
    let tests: int[][] = [];            // les tests de chaque bloc qui arrêtent le programme, par leur rang dans la fonction
    let fills: int[] = [];              // l'instruction qui remplit un tel registre ; NONE : un paramètre
    let blockOf: int[] = [];            // et son bloc
    let others: int[][int] = [];        // pour les autres registres : les instructions qui les remplissent, dans chaque bloc
    let links: int[];                   // le maillon de chaque instruction, ou NONE
    let meetings: int[int] = [];        // celui d'un registre au début d'un bloc
    let compared: int[int] = [];        // celui d'un registre comparé à un autre, là où il l'est
    let params: int[] = [];             // celui de chaque paramètre
}
private struct Todo { view: int; link: int; block: int; at: int; register: int; }

class Ranger {
    let routines: Routine?[];
    let blocks: DataBlock[] = [];       // les données du programme
    let isOpen: bool[];                 // quelqu'un d'autre peut appeler cette fonction : on ne sait pas ce qu'il lui donne
    private let views: View?[] = [];
    private let callers: int[][] = [];
    private let calls: int[] = [];      // combien d'appels de chaque fonction
    private let chain: ChainLink[] = [];
    private let facts: Fact[] = [];
    private let todo: Todo[] = [];
    let doubts: Doubt[] = [];
    private let meetings: Todo[] = [];
    private let numbers: int[int] = []; // le maillon de chaque nombre connu
    private var unknown: int = 0;

    method run() {
        if (!routines.any(f => f != null && f.code.any(x => x.step is Branch && isOver(x.test)))) { return; }
        for (let _ in routines) { views.push(null); callers.push([]); calls.push(0); }
        for (let i, f in routines) {
            if (f == null) { continue; }
            for (let x in f.code) {
                if (x.step is Function) { isOpen[x.n] = true; }
                else if (x.step is Call) { calls[x.n]++; if (callers[x.n].length == 0 || callers[x.n].last() != i) { callers[x.n].push(i); } }
            }
        }
        unknown = fixed(anything(), NONE);
        for (let i, f in routines) { if (f != null && f.code.any(x => x.step is Branch && isDoubtful(x))) { ask(viewOf(i)!); } }
        findCeilings();
        findSlow();
        solve();
        for (let d in doubts) {
            let code = routines[d.view]!.code;
            if (isUseless(code[d.at].test, seen(d.a), seen(d.b))) { code[d.at] = Ins { step: Step.Nothing }; }
        }
    }

    // Un calcul, ou un indice comparé à une longueur connue.
    private method(bool) isDoubtful(x: Ins) { return isOver(x.test) && x.test is AddOver or SubOver or MulOver || x.test is AboveEqual && x.b == NONE; }

    private method ask(v: View) {
        for (let i, b in v.plan.blocks) {
            if (b.rank < 0) { continue; }
            for (let at in b.first..<b.end) {
                let x = v.r.code[at];
                if (!(x.step is Branch) || !isDoubtful(x) || x.a < 0 || !v.plan.isEnding[x.c]) { continue; }
                let a = source(v, x.a, i, at);
                doubts.push(Doubt { view: v.id, at: at, a: a, b: if (x.b >= 0) source(v, x.b, i, at) else numbered(x.n) });
            }
        }
        climb();
    }

    // --- Remonter ---

    private method(View?) viewOf(id: int) {
        if (let v = views[id]) { return v; }
        let r = routines[id] ?? return null;
        let plan = Plan { r: r, isReader: [] };
        plan.shape();
        let v = View { id: id, r: r, plan: plan, count: countChanges(r), links: [NONE; r.code.length] };
        for (let _ in r.reals) { v.fills.push(NONE); v.blockOf.push(0); }
        for (let _ in r.params) { v.params.push(NONE); }
        for (let i, b in plan.blocks) {
            let before = b.before.filter(p => plan.blocks[p].rank >= 0);
            v.only.push(if (before.length == 1) before[0] else NONE);
            let tests: int[] = [];
            for (let at in b.first..<b.end) {
                let x = r.code[at];
                if (x.step is Branch && x.a >= 0 && plan.isEnding[x.c] && !isOver(x.test)) { tests.push(at); }
                if (x.to < 0) { continue; }
                if (v.count[x.to] == 1) { v.fills[x.to] = at; v.blockOf[x.to] = i; continue; }
                let key = i * r.reals.length + x.to;
                if (let all = v.others[key]) { all.push(at); } else { v.others[key] = [at]; }
            }
            v.tests.push(tests);
        }
        views[id] = v;
        return v;
    }

    private method(int) fixed(e: Extent, home: int) {
        chain.push(ChainLink { x: Ins { step: Step.Nothing }, home: home, extent: e, isFixed: true });
        return chain.length - 1;
    }
    private method(Source) numbered(n: int) {
        let link = numbers[n] ?? fixed(from(n, n), NONE);
        numbers[n] = link;
        return Source { link: link, first: 0, end: 0 };
    }

    // Ce registre, juste avant cette instruction.
    private method(Source) source(v: View, register: int, block: int, at: int, next: int) {
        let link = linkAt(v, register, block, at);
        let first = facts.length;
        if (chain[link].home != NONE) {
            if (next != NONE) { addEdge(v, register, block, next); }
            gather(v, register, chain[link].home, block, at, first);
        }
        return Source { link: link, first: first, end: facts.length };
    }
    private method(Source) source(v: View, register: int, block: int, at: int) { return source(v, register, block, at, NONE); }

    private method(int) linkAt(v: View, register: int, block: int, at: int) {
        if (register < 0 || v.r.reals[register]) { return unknown; }
        if (v.count[register] == 1) { return if (v.fills[register] == NONE) paramLink(v, register) else fillLink(v, v.blockOf[register], v.fills[register]); }
        let width = v.r.reals.length;
        var b = block; var limit = at;
        while (true) {
            if (let all = v.others[b * width + register]) {
                for (let k in all.length - 1..0 by -1) { if (all[k] < limit) { return remembered(v, register, block, at, fillLink(v, b, all[k])); } }
            }
            if (let known = v.meetings[b * width + register]) { return known; }
            if (b == 0) { return if (v.plan.blocks[0].before.length > 0) unknown else paramLink(v, register); }
            if (v.only[b] == NONE) {
                chain.push(ChainLink { x: Ins { step: Step.Nothing }, home: b });
                let link = chain.length - 1;
                v.meetings[b * width + register] = link;
                todo.push(Todo { view: v.id, link: link, block: b, at: NONE, register: register });
                meetings.push(todo.last());
                return remembered(v, register, block, at, link);
            }
            b = v.only[b];
            limit = v.plan.blocks[b].end;
        }
    }
    // Un long chemin ne se remonte qu'une fois.
    private method(int) remembered(v: View, register: int, block: int, at: int, link: int) {
        let key = block * v.r.reals.length + register;
        if (v.others[key] == null && v.meetings[key] == null) { v.meetings[key] = link; }
        return link;
    }

    private method(int) paramLink(v: View, register: int) {
        for (let k, p in v.r.params) {
            if (p != register) { continue; }
            if (v.params[k] != NONE) { return v.params[k]; }
            if (isOpen[v.id] || calls[v.id] > MOST_CALLS) { v.params[k] = unknown; return unknown; }
            chain.push(ChainLink { x: Ins { step: Step.Nothing }, home: 0 });
            v.params[k] = chain.length - 1;
            todo.push(Todo { view: v.id, link: v.params[k], block: NONE, at: k, register: register });
            return v.params[k];
        }
        return unknown;                 // jamais rempli
    }

    // Le maillon de cette instruction.
    private method(int) fillLink(v: View, block: int, at: int) {
        if (v.links[at] != NONE) { return v.links[at]; }
        let x = v.r.code[at];
        var link = NONE;
        if (x.step is Number) { link = numbered(x.n).link; }
        else if (x.step is SetIf or SetIfReal) { link = fixed(from(0, 1), block); }
        else if (x.step is LowestBit or HighestBit) { link = fixed(from(0, 63), block); }
        else if (x.step is Load) { link = fixed(loaded(x), block); }
        else if (!isFollowed(x.step) || x.scale != 1 || x.step is Call && routines[x.n] == null) { link = fixed(anything(), block); }
        else {
            chain.push(ChainLink { x: if (x.step is Copy or Call) Ins { step: Step.Nothing } else x, home: block });
            link = chain.length - 1;
            todo.push(Todo { view: v.id, link: link, block: block, at: at, register: NONE });
        }
        v.links[at] = link;
        return link;
    }
    private method(bool) isFollowed(s: Step) {
        return s is Copy or Call or Add or Subtract or Multiply or And or Or or Xor or ShiftLeft or ShiftRight or ShiftZero or Divide or Modulo or DivideWhole or ModuloWhole
            or Negate or Invert;
    }
    private method(Extent) loaded(x: Ins) {
        if (x.size == 8 && x.about is Head && x.n == LIST_LENGTH && x.b == NONE) { return from(0, LONGEST); }
        if (isBlock(x.a) && blockOf(x.a) < blocks.length && blocks[blockOf(x.a)].isConstant) { return valuesIn(blocks[blockOf(x.a)], x); }
        let bits = 8 * abs(x.size);
        return if (bits > 32) anything() else if (x.size > 0) from(0, (1 << bits) - 1) else from(-(1 << bits - 1), (1 << bits - 1) - 1);
    }

    // Un tableau constant : ce nombre est forcément l'un des siens.
    private method(Extent) valuesIn(b: DataBlock, x: Ins) {
        let length = max(b.bytes.length, b.empty);
        if (x.b == NONE) { let n = b.numberAt(x.n, x.size) ?? return anything(); return from(n, n); }
        if (length / x.scale * (b.links.length + 1) > MOST_READ) { return anything(); }
        var all = nothing();
        var at = (x.n % x.scale + x.scale) % x.scale;
        while (at + abs(x.size) <= length) {
            let n = b.numberAt(at, x.size) ?? return anything();
            all = all.joined(from(n, n));
            at += x.scale;
        }
        return if (all.isEmpty()) anything() else all;
    }

    // Donne leurs sources aux maillons qui n'en ont pas encore, ce qui en demande d'autres.
    private method climb() {
        while (todo.length > 0) {
            let t = todo.pop();
            let v = views[t.view]!;
            let link = chain[t.link];
            if (t.block == NONE) { fromCallers(v.id, link, t.at); continue; }
            if (t.at == NONE) {
                for (let p in v.plan.blocks[t.block].before) { if (v.plan.blocks[p].rank >= 0) { link.sources.push(source(v, t.register, p, v.plan.blocks[p].end, t.block)); } }
                continue;
            }
            if (t.register != NONE) { link.sources.push(source(v, t.register, t.block, t.at)); continue; }
            let x = v.r.code[t.at];
            if (x.step is Call) { fromReturns(x.n, link); continue; }
            link.sources.push(source(v, x.a, t.block, t.at));
            if (x.step is Copy or Negate or Invert) { continue; }
            link.sources.push(if (x.b >= 0) source(v, x.b, t.block, t.at) else numbered(x.n));
            if (!(x.step is Add or Subtract or Multiply)) { continue; }
            for (let k in t.at - 1..max(t.at - 4, v.plan.blocks[t.block].first) by -1) {
                let y = v.r.code[k];
                if (y.step is Branch && y.test is AddOver or SubOver or MulOver && isSameWork(y, x)) { link.isChecked = true; break; }
                if (y.to >= 0 && (y.to == x.a || y.to == x.b)) { break; }
            }
        }
    }
    private method fromCallers(id: int, link: ChainLink, k: int) {
        for (let c in callers[id]) {
            let v = viewOf(c)!;
            for (let i, b in v.plan.blocks) {
                for (let at in b.first..<b.end) {
                    let x = v.r.code[at];
                    if (!(x.step is Call) || x.n != id) { continue; }
                    link.sources.push(if (b.rank < 0) Source { link: unknown, first: 0, end: 0 } else source(v, v.r.lists[x.c][k], i, at));
                }
            }
        }
    }
    private method fromReturns(id: int, link: ChainLink) {
        let v = viewOf(id)!;
        for (let i, b in v.plan.blocks) {
            if (b.rank < 0 || b.end == b.first) { continue; }
            let x = v.r.code[b.end - 1];
            if (!(x.step is Return)) { continue; }
            link.sources.push(if (x.a >= 0) source(v, x.a, i, b.end - 1) else Source { link: unknown, first: 0, end: 0 });
        }
    }

    // --- Ce que disent les tests ---

    // Ceux par lesquels il a fallu passer depuis que ce registre est rempli, du plus proche au plus lointain.
    private method gather(v: View, register: int, home: int, block: int, at: int, first: int) {
        var b = block; var limit = at;
        for (let _ in 1..MOST_CLIMBS) {
            let tests = v.tests[b];
            for (let k in tests.length - 1..0 by -1) {
                if (tests[k] >= limit) { continue; }
                if (b == home && isFilledBetween(v, register, b, tests[k], limit)) { return; }
                let x = v.r.code[tests[k]];
                if (x.a == register || x.b == register) { learn(v, register, x with { test: opposite(x.test) }, b, tests[k]); }
            }
            if (b == home || b == 0 || facts.length - first >= MOST_FACTS) { return; }
            if (v.only[b] != NONE) { addEdge(v, register, v.only[b], b); }
            b = v.plan.blocks[b].above;
            limit = v.plan.blocks[b].end;
        }
    }
    private method(bool) isFilledBetween(v: View, register: int, block: int, at: int, limit: int) {
        if (v.count[register] == 1) { return v.fills[register] != NONE && v.fills[register] > at; }
        let all = v.others[block * v.r.reals.length + register] ?? return false;
        return all.any(k => k > at && k < limit);
    }
    // Pour aller de ce bloc à cet autre, il faut que son dernier test ait répondu ainsi.
    private method addEdge(v: View, register: int, block: int, next: int) {
        let b = v.plan.blocks[block];
        if (b.end == b.first || b.next.length != 2 || b.next[0] == b.next[1]) { return; }
        let x = v.r.code[b.end - 1];
        if (!(x.step is Branch) || isOver(x.test) || x.a != register && x.b != register) { return; }
        learn(v, register, x with { test: if (b.next[0] == next) x.test else opposite(x.test) }, block, b.end - 1);
    }
    private method learn(v: View, register: int, x: Ins, block: int, at: int) {
        if (x.a == x.b) { return; }
        let other = if (x.a == register) x.b else x.a;
        if (other < 0 && x.a != register) { return; }               // une adresse
        facts.push(Fact {
            test: if (x.a == register) x.test else swapped(x.test), n: x.n,
            other: if (other < 0) NONE else linkAt(v, other, block, at), near: if (other < 0) NONE else nearLink(v, other, block, at)
        });
    }
    private method(int) nearLink(v: View, register: int, block: int, at: int) {
        let plain = linkAt(v, register, block, at);
        if (chain[plain].home == NONE) { return plain; }
        let key = at * v.r.reals.length + register;
        if (let known = v.compared[key]) { return known; }
        chain.push(ChainLink { x: Ins { step: Step.Nothing } });
        v.compared[key] = chain.length - 1;
        todo.push(Todo { view: v.id, link: chain.length - 1, block: block, at: at, register: register });
        return chain.length - 1;
    }

    // --- Ce que l'on sait des boucles sans compter leurs tours ---

    // `for (let i in premier..dernier)` finit par « i différent de dernier + 1 », i n'avançant que de 1 et ayant commencé avant.
    private method findCeilings() {
        for (let m in meetings) {
            let v = views[m.view]!;
            let link = chain[m.link];
            let before = v.plan.blocks[m.block].before.filter(p => v.plan.blocks[p].rank >= 0);
            var top = NONE;
            var isSure = true;
            for (let k, s in link.sources) {
                let y = chain[s.link];
                let isNext = isPlusOne(y) && y.sources[0].link == m.link && v.plan.meet(m.block, before[k]) == m.block;
                link.isNext.push(isNext);
                if (!isNext) { continue; }
                let last = lastOf(v, m.block, s);
                if (last == NONE || top != NONE && top != last) { isSure = false; break; }
                top = last;
            }
            if (top == NONE || !isSure) { continue; }
            for (let k, s in link.sources) { if (!link.isNext[k] && !startsBelow(s, top)) { isSure = false; break; } }
            if (isSure) { link.ceiling = top; }
        }
    }
    private method(bool) isPlusOne(l: ChainLink) {
        if (!(l.x.step is Add) || l.sources.length != 2) { return false; }
        let by = chain[l.sources[1].link];
        return by.isFixed && by.extent.low == 1 && by.extent.high == 1;
    }
    // Le dernier nombre de la boucle, d'après le test qui la fait recommencer. Il ne doit pas changer pendant qu'elle tourne.
    private method(int) lastOf(v: View, top: int, s: Source) {
        for (let k in s.first..<s.end) {
            let f = facts[k];
            if (!(f.test is NotEqual)) { continue; }
            if (f.other == NONE) { if (f.n != LEAST) { return numbered(f.n - 1).link; } continue; }
            let limit = chain[f.other];
            if (limit.home == NONE) { if (limit.isFixed && limit.extent.low == limit.extent.high && limit.extent.low != LEAST) { return numbered(limit.extent.low - 1).link; } continue; }
            if (!isPlusOne(limit)) { continue; }
            let last = limit.sources[0].link;
            if (chain[last].home != NONE && isBefore(v, limit.home, top) && isBefore(v, chain[last].home, top)) { return last; }
        }
        return NONE;
    }
    private method(bool) isBefore(v: View, a: int, b: int) { return a != b && v.plan.meet(a, b) == a; }
    private method(bool) startsBelow(s: Source, top: int) {
        let l = chain[s.link];
        let isNumber = chain[top].home == NONE;
        let most = chain[top].extent.high;              // si c'est un nombre connu
        if (s.link == top || isNumber && l.isFixed && l.extent.high <= most) { return true; }
        for (let k in s.first..<s.end) {
            let f = facts[k];
            if (!(f.test is Less or LessEqual or Equal)) { continue; }
            if (f.other == top || isNumber && f.other == NONE && (f.n <= most || f.test is Less && f.n - 1 == most)) { return true; }
        }
        return false;
    }

    // Les maillons qui tournent en rond sans rien faire d'autre qu'avancer ou reculer un peu. Chaque rond reçoit un maillon de plus : ce qui y entre.
    private method findSlow() {
        let count = chain.length;
        let rank = [0; count]; let low = [0; count];            // l'ordre où on les découvre, et le plus ancien que l'on peut atteindre
        let isOpen = [false; count];
        let path: int[] = []; let turns: int[] = [];
        let open: int[] = [];
        var next = 1;
        for (let start in 0..<count) {
            if (rank[start] != 0 || !isSlow(start)) { continue; }
            path.push(start); turns.push(0);
            while (path.length > 0) {
                let i = path.last();
                if (turns.last() == 0 && rank[i] == 0) { rank[i] = next; low[i] = next; next++; open.push(i); isOpen[i] = true; }
                let sources = chain[i].sources;
                let k = turns.last();
                if (k < (if (chain[i].x.step is Nothing) sources.length else 1)) {
                    turns[turns.length - 1]++;
                    let to = sources[k].link;
                    if (!isSlow(to)) { continue; }
                    if (rank[to] == 0) { path.push(to); turns.push(0); } else if (isOpen[to]) { low[i] = min(low[i], rank[to]); }
                    continue;
                }
                path.pop(); turns.pop();
                if (path.length > 0) { low[path.last()] = min(low[path.last()], low[i]); }
                if (low[i] != rank[i]) { continue; }
                let from = open.indexOf(i)!;
                if (from < open.length - 1) { gatherSlow(open.slice(from, open.length)); }
                while (open.length > from) { isOpen[open.pop()] = false; }
            }
        }
    }
    private method(bool) isSlow(i: int) {
        let l = chain[i];
        if (l.isFixed || l.sources.length == 0) { return false; }
        if (l.x.step is Nothing) { return true; }
        if (!(l.x.step is Add or Subtract)) { return false; }
        let by = chain[l.sources[1].link];
        return by.isFixed && by.extent.low == by.extent.high && by.extent.low >= -SLOW && by.extent.low <= SLOW;
    }
    private method gatherSlow(all: int[]) {
        let group = chain.length;
        let entries = ChainLink { x: Ins { step: Step.Nothing } };
        for (let i in all) { chain[i].group = group; }
        for (let i in all) {
            if (chain[i].x.step is Nothing) { for (let s in chain[i].sources) { if (chain[s.link].group != group) { entries.sources.push(s); } } }
            entries.users.push(i);
        }
        chain.push(entries);
    }

    // --- Écarter les limites ---

    private method solve() {
        let waiting: int[] = [];
        for (let i, l in chain) {
            for (let s in l.sources) {
                chain[s.link].users.push(i);
                for (let k in s.first..<s.end) { if (facts[k].near != NONE) { chain[facts[k].near].users.push(i); } }
            }
            if (l.ceiling != NONE) { chain[l.ceiling].users.push(i); }
            if (!l.isFixed) { waiting.push(i); l.isWaiting = true; }        // le dernier trouvé est le plus loin des vérifications : il passe d'abord
        }
        while (waiting.length > 0) {
            let l = chain[waiting.pop()];
            l.isWaiting = false;
            let now = l.extent.joined(computed(l));
            if (now == l.extent) { continue; }
            l.changes++;
            l.extent = if (l.changes > MOST_CHANGES) anything() else if (l.x.step is Nothing && l.changes > FREE_CHANGES) further(l.extent, now) else now;
            for (let u in l.users) { if (!chain[u].isWaiting) { chain[u].isWaiting = true; waiting.push(u); } }
        }
        for (let _ in 1..3) {
            for (let i in chain.length - 1..0 by -1) {
                let l = chain[i];
                if (l.isFixed) { continue; }
                let now = computed(l);
                l.extent = from(max(now.low, l.extent.low), min(now.high, l.extent.high));
            }
        }
    }
    private method(Extent) further(old: Extent, now: Extent) {
        let low = if (now.low == old.low) old.low else -1 - (STEPS.find(s => -1 - s <= now.low) ?? MOST);
        let high = if (now.high == old.high) old.high else STEPS.find(s => s >= now.high) ?? MOST;
        return from(if (now.low >= 0 && now.low < old.low) 0 else low, high);
    }

    private method(Extent) computed(l: ChainLink) {
        let e = plainly(l);
        if (l.group == NONE || e.isEmpty()) { return e; }
        let start = chain[l.group].extent;
        return if (start.low < -START_LIMIT || start.high > START_LIMIT) e else from(max(e.low, -SLOW_LIMIT), min(e.high, SLOW_LIMIT));
    }
    private method(Extent) plainly(l: ChainLink) {
        if (l.x.step is Nothing) {
            var all = nothing();
            for (let k, s in l.sources) { if (l.ceiling == NONE || !l.isNext[k]) { all = all.joined(seen(s)); } }
            if (l.ceiling != NONE && !all.isEmpty()) { all.high = max(all.high, chain[l.ceiling].extent.high); }
            return all;
        }
        let a = seen(l.sources[0]);
        return extentOf(l.x.step, a, if (l.sources.length > 1) seen(l.sources[1]) else a, l.isChecked);
    }

    // Les limites d'un maillon, avec ce que l'on en sait à cet endroit.
    method(Extent) seen(s: Source) {
        var e = chain[s.link].extent;
        for (let k in s.first..<s.end) {
            let f = facts[k];
            let o = if (f.near == NONE) from(f.n, f.n) else chain[f.near].extent;
            if (o.isEmpty() || e.isEmpty()) { return nothing(); }
            match (f.test) {
                Less => { if (o.high == LEAST) { return nothing(); } e.high = min(e.high, o.high - 1); }
                LessEqual => { e.high = min(e.high, o.high); }
                Greater => { if (o.low == MOST) { return nothing(); } e.low = max(e.low, o.low + 1); }
                GreaterEqual => { e.low = max(e.low, o.low); }
                Equal => { e = from(max(e.low, o.low), min(e.high, o.high)); }
                NotEqual => {
                    if (o.low == o.high && e.low == o.low) { if (e.low == MOST) { return nothing(); } e.low++; }
                    else if (o.low == o.high && e.high == o.low) { if (e.high == LEAST) { return nothing(); } e.high--; }
                }
                // Sans regarder le signe : plus petit qu'un nombre positif, c'est aussi ne pas être négatif.
                Below => { if (o.low >= 0) { e = from(max(e.low, 0), min(e.high, o.high - 1)); } }
                BelowEqual => { if (o.low >= 0) { e = from(max(e.low, 0), min(e.high, o.high)); } }
                else => {}
            }
        }
        return if (e.isEmpty()) nothing() else e;
    }
}
