// Ne compte pas une référence qui ne sert à rien. Dans
//
//     for (let a in astres) { a.x += dt * a.vx; }
//
// `a` ajoute 1 au compteur de l'objet, et le retire à la fin du tour. L'objet appartient déjà au tableau : si rien ne peut l'en faire disparaître
// entre les deux, le compteur n'a pas à bouger. La boucle n'a alors plus d'appel non plus, celui qui effacerait l'objet, et les étapes suivantes
// l'améliorent mieux.
//
// Une référence est « tenue » entre l'endroit où l'on ajoute 1 et celui où l'on retire 1. On suit tous les chemins de l'un à l'autre, y compris
// quand plusieurs variables désignent le même objet, comme dans `p = p.suivant` ou `if (p.x > grand.x) { grand = p; }`. Les deux s'enlèvent si,
// tant qu'elle est tenue :
// - rien d'autre ne retire 1 à un compteur, ni n'en regarde un : ce qui était en vie au début le reste donc, et personne ne voit la différence ;
// - chaque chemin retire exactement ce qu'il a ajouté.
import m_ir;
import m_loops;

private let MOST_NAMES = 12;        // au-delà, une référence qui passe par tant de registres reste comptée
private let MOST_VISITS = 400;      // de blocs, à la suite d'un seul +1
private let MAYBE = -1;             // ce registre contient null : tenu ou non, cela revient au même
private let OPEN = -2;              // on ne sait pas encore

// À un endroit : les registres qui contiennent le même objet, et combien de fois il est tenu.
private class Grip {
    let first: int[];           // pour chaque registre, le premier de ceux qui contiennent le même objet
    let held: int[];            // pour chacun de ces premiers

    method(Grip) twin() { return Grip { first: first.copy(), held: held.copy() }; }
    method(bool) isHolding() { return held.any(n => n > 0); }

    method add(i: int) { held[first[i]] = max(held[first[i]], 0) + 1; }
    // Faux si rien ne la tenait.
    method(bool) take(i: int) {
        let k = first[i];
        if (held[k] > 0) { held[k]--; return true; }
        return held[k] == MAYBE;
    }

    // Ce registre change. Faux si plus aucun autre ne tient l'ancien objet : personne ne le rendrait.
    method(bool) leave(i: int) {
        let k = first[i];
        let others = first.length - 1;
        var next = NONE;
        for (let j in others..0 by -1) { if (j != i && first[j] == k) { next = j; } }
        if (next == NONE) { if (held[k] > 0) { return false; } }
        else if (k == i) {
            for (let j, f in first) { if (f == k) { first[j] = next; } }
            held[next] = held[k];
        }
        first[i] = i;
        held[i] = 0;
        return true;
    }
    method(bool) copy(to: int, from: int) {
        if (first[to] == first[from]) { return true; }
        if (!leave(to)) { return false; }
        first[to] = first[from];
        if (first[from] > to) {
            let k = first[from];
            for (let j, f in first) { if (f == k) { first[j] = to; } }
            held[to] = held[k];
            held[k] = 0;
        }
        return true;
    }

    // Ce qui est vrai par les deux chemins ; null s'ils ne tiennent pas la même chose. Là où l'un voit un seul objet et l'autre deux, ce qui le tenait
    // se partage : on ne le fait que s'il n'y a qu'une façon.
    method(Grip?) meet(b: Grip) {
        let both = (0..<first.length).toArray();
        for (let i, _ in both) { for (let j in 0..<i) { if (first[j] == first[i] && b.first[j] == b.first[i]) { both[i] = both[j]; break; } } }
        let shares = both.map(i => if (held[first[i]] == MAYBE && b.held[b.first[i]] == MAYBE) MAYBE else OPEN);
        let objects = (0..<both.length).filter(i => both[i] == i);
        var isNew = true;
        while (isNew) {
            isNew = false;
            for (let grip in [this, b]) {
                for (let k, all in grip.held) {
                    if (grip.first[k] != k || all == MAYBE) { continue; }
                    let parts = objects.filter(i => grip.first[i] == k);
                    let left = parts.filter(i => shares[i] == OPEN);
                    var rest = all;
                    for (let i in parts) { if (shares[i] != OPEN) { rest -= shares[i]; } }
                    if (rest < 0 || rest > 0 && left.length == 0) { return null; }
                    if (left.length > 0 && (rest == 0 || left.length == 1)) { for (let i in left) { shares[i] = rest; } isNew = true; }
                }
            }
        }
        for (let i, n in shares) { if (both[i] != i) { shares[i] = 0; } else if (n == OPEN) { return null; } }
        return Grip { first: both, held: shares };
    }
    method(bool) isSame(b: Grip) { return first == b.first && held == b.held; }
}

// Une référence : tous les registres par où elle passe, et les endroits où l'on ajoute 1. Voir `key`.
private class Web { let registers: int[]; var adds: int[] = []; var isTaken: bool = false; }

class Holder {
    let r: Routine;
    let isReader: bool[];
    let isQuiet: bool[];
    private var plan: Plan? = null;
    private var blocks: CodeBlock[] = [];
    private let names: int[] = [];              // pour chaque registre, celui qui représente tous ceux par où passe la même référence
    private var webs: Web[] = [];
    // Ce que l'on suit : une référence, ou plusieurs.
    private var ranks: int[int] = [];           // le rang de chacun de ses registres
    private var grips: Grip[int] = [];          // ce que l'on sait au début de chaque bloc où l'on arrive en la tenant
    private var from: int[][int] = [];          // les blocs d'où l'on y arrive ainsi
    private var seen: bool[int] = [];           // les +1 et les -1 rencontrés
    private var open: int[] = [];               // les blocs à suivre
    private var other: int = NONE;              // le registre d'une autre référence, rendue pendant que celle-ci est tenue

    // Vrai si des comptes ont disparu.
    method(bool) run() {
        if (!r.code.any(isTaking) || !r.code.any(isAdding)) { return false; }
        let plan = Plan { r: r, isReader: isReader };
        plan.prepare();
        if (plan.givesLast) { return false; }           // les chemins qui arrêtent le programme ne se suivent pas : un objet y disparaîtrait
        this.plan = plan;
        blocks = plan.blocks;
        webs = findWebs();
        var hasChanged = false;
        var isChanged = true;
        while (isChanged) {             // une référence qui n'est plus comptée ne gêne plus celles qui l'entourent
            isChanged = false;
            for (let k in webs.length - 1..0 by -1) {
                let web = webs[k];
                if (attempt(web, web.adds)) { isChanged = true; }                   // tous ses +1 ensemble, ou un par un
                else if (web.adds.length > 1) { for (let at in web.adds) { if (isAdding(at) && attempt(web, [at])) { isChanged = true; } } }
            }
            for (let web in webs) { web.adds = web.adds.filter(isAdding); }
            webs = webs.filter(w => w.adds.length > 0);
            hasChanged = hasChanged || isChanged;
        }
        if (hasChanged) { plan.write(); }
        return hasChanged;
    }

    private method(bool) isCount(x: Ins) { return x.about is Count && x.a >= 0 && x.b < 0 && x.n == 0 && x.size == 4; }
    private method(bool) isAdding(x: Ins) { return x.step is AddNumber && x.c == 1 && isCount(x); }
    private method(bool) isTaking(x: Ins) { return x.step is CountDown && isCount(x); }

    // Un endroit : son bloc, et son rang dans ce bloc.
    private method(int) key(b: int, k: int) { return b << 32 | k; }
    private method(bool) isAdding(at: int) { return isAdding(blocks[at >> 32].code[at & 0xFFFFFFFF]); }

    // Vrai si ces +1 ont disparu. Deux références se gênent parfois l'une l'autre, comme un tableau que l'on parcourt et l'élément que l'on en garde,
    // rendus l'un après l'autre : on les suit alors ensemble.
    private method(bool) attempt(web: Web, adds: int[]) {
        let all = [web];
        let starts = adds.copy();
        while (true) {
            ranks = [];
            for (let w in all) { for (let v in w.registers) { ranks[v] = ranks.length; } }
            other = NONE;
            if (follow(starts)) { forget(); return true; }
            if (other == NONE) { return false; }
            let next = webs.find(w => w.registers.contains(other)) ?? return false;
            if (ranks.length + next.registers.length > MOST_NAMES) { return false; }
            all.push(next);
            starts.pushAll(next.adds.filter(isAdding));
        }
    }

    // --- Les registres d'une même référence ---

    private method(int) nameOf(v: int) {
        var n = v;
        while (names[n] != n) { names[n] = names[names[n]]; n = names[n]; }
        return n;
    }
    private method(Web[]) findWebs() {
        for (let v in 0..<r.reals.length) { names.push(v); }
        for (let x in r.code) { if (x.step is Copy && !r.reals[x.to]) { names[nameOf(x.to)] = nameOf(x.a); } }
        let all: Web[int] = [];
        for (let i, b in blocks) {
            for (let k, x in b.code) {
                if (!isTaking(x) && !isAdding(x)) { continue; }
                let n = nameOf(x.a);
                let web = all[n] ?? Web { registers: [] };
                all[n] = web;
                if (isTaking(x)) { web.isTaken = true; } else { web.adds.push(key(i, k)); }
            }
        }
        for (let v in 0..<r.reals.length) { all[nameOf(v)]?.registers.push(v); }
        return all.values().filter(w => w.adds.length > 0 && w.isTaken && w.registers.length <= MOST_NAMES);
    }

    // --- Suivre une référence ---

    // Vrai si, à partir de ces +1, chaque chemin rend ce qu'il a pris sans que personne ne le voie.
    private method(bool) follow(adds: int[]) {
        grips = []; from = []; seen = []; open = [];
        var visits = 0;
        for (let at in adds) {
            if (seen.contains(at)) { continue; }
            if (!walk(at >> 32, at & 0xFFFFFFFF, nothing())) { return false; }
            while (open.length > 0) {
                let next = open.pop();
                visits++;
                if (visits > MOST_VISITS || !walk(next, 0, grips[next]!.twin())) { return false; }
                if (open.length > 0) { continue; }
                for (let b in grips.keys()) { if (!enter(b)) { return false; } }
            }
        }
        return true;
    }
    private method(Grip) nothing() { return Grip { first: (0..<ranks.length).toArray(), held: [0; ranks.length] }; }

    // Personne n'arrive dans ce bloc sans la tenir, sauf quand le registre qui la tiendrait contient null.
    private method(bool) enter(b: int) {
        for (let p in blocks[b].before) {
            if (from[b]!.contains(p) || isNever(p)) { continue; }
            for (let way, to in blocks[p].next) {
                if (to != b) { continue; }
                let empty = nullOn(p, way);
                if (empty == null) { return false; }
                let grip = nothing();
                grip.held[empty] = MAYBE;
                if (!join(b, grip)) { return false; }
            }
        }
        return true;
    }

    // Suit un bloc à partir d'ici, jusqu'à ne plus rien tenir.
    private method(bool) walk(b: int, first: int, grip: Grip) {
        let code = blocks[b].code;
        for (let k in first..<code.length) {
            let x = code[k];
            let i = if (x.a >= 0) ranks[x.a] else null;
            if (i != null && isAdding(x)) {
                grip.add(i);
                seen[key(b, k)] = true;
                continue;
            }
            if (i != null && isTaking(x)) {
                if (!grip.take(i)) { return false; }
                seen[key(b, k)] = true;
                if (!grip.isHolding()) { return true; }
                continue;
            }
            if (!isHarmless(x)) { if (isTaking(x)) { other = x.a; } return false; }
            let to = if (x.to >= 0) ranks[x.to] else null;
            if (to == null) { continue; }
            if (!(if (x.step is Copy && i != null) grip.copy(to, i) else grip.leave(to))) { return false; }
            if (x.step is Number && x.n == 0) { grip.held[to] = MAYBE; }
        }
        if (code.length > 0 && code.last().step is Return) { return false; }
        for (let way, to in blocks[b].next) {
            if (way == 0 && isTaken(b)) { continue; }               // un compteur n'arrive pas à 0 ici
            if (!arrive(b, to, way, grip)) { return false; }
        }
        return true;
    }

    // Ne peut ni retirer 1 à un compteur, ni en regarder un.
    private method(bool) isHarmless(x: Ins) {
        if (x.step is Call && isQuiet[x.n]) { return true; }
        if (plan!.isWild(x) || x.step is CountDown) { return false; }
        match (x.step) {
            Load, Store, StoreNumber, AddNumber => {
                if (x.about is Count) { return x.step is AddNumber && x.c > 0; }
                if (!(x.about is Any) || isSlot(x.a)) { return true; }
                return isBlock(x.a) && x.b < 0 && x.n >= 8;         // un champ « static »
            }
            else => return true;
        }
    }

    // Ce bloc se termine par un des -1 suivis : son saut, vers ce qui efface l'objet, ne sert plus.
    private method(bool) isTaken(b: int) { return blocks[b].next.length > 1 && seen.contains(key(b, blocks[b].code.length - 1)) && isTaking(blocks[b].code.last()); }
    // On n'y arrive que par un tel saut.
    private method(bool) isNever(b: int) {
        let before = blocks[b].before;
        return blocks[b].rank < 0 || before.length > 0 && before.all(p => isTaken(p) && blocks[p].next[0] == b);
    }

    // Le rang du registre qui contient null quand on sort de ce bloc par ce chemin.
    private method(int?) nullOn(b: int, way: int) {
        if (blocks[b].code.length == 0) { return null; }
        let x = blocks[b].code.last();
        if (!(x.step is Branch) || x.b >= 0 || x.n != 0 || plan!.isEnding[x.c]) { return null; }
        return if (x.test is Equal && way == 0 || x.test is NotEqual && way == 1) ranks[x.a] else null;
    }
    // Le programme passe d'un bloc à l'autre en tenant cela.
    private method(bool) arrive(b: int, to: int, way: int, grip: Grip) {
        let now = grip.twin();
        if (let empty = nullOn(b, way)) {
            now.held[now.first[empty]] = MAYBE;
            if (!now.isHolding()) { return true; }
        }
        if (!from.contains(to)) { from[to] = []; }
        if (!from[to]!.contains(b)) { from[to]!.push(b); }
        return join(to, now);
    }
    // Tous les chemins doivent être d'accord.
    private method(bool) join(to: int, now: Grip) {
        let old = grips[to];
        let both = if (old == null) now else old.meet(now) ?? return false;
        if (old != null && both.isSame(old)) { return true; }
        grips[to] = both;
        if (!open.contains(to)) { open.push(to); }
        return true;
    }

    // --- Ne plus compter ---

    private method forget() {
        let ended: int[] = [];
        for (let at in seen.keys()) { if (isTaken(at >> 32) && !ended.contains(at >> 32)) { ended.push(at >> 32); } }
        for (let at in seen.keys()) { blocks[at >> 32].code[at & 0xFFFFFFFF] = Ins { step: Step.Nothing }; }
        for (let b in ended) { cut(b, 0); }
    }
    // Ce chemin n'existe plus, ni ceux qui ne partaient que de là.
    private method cut(b: int, way: int) {
        let to = blocks[b].next.removeAt(way);
        let before = blocks[to].before;
        if (let at = before.indexOf(b)) { before.removeAt(at); }
        if (before.length > 0 || to == 0) { return; }
        while (blocks[to].next.length > 0) { cut(to, 0); }
        blocks[to].rank = -1;
    }
}
