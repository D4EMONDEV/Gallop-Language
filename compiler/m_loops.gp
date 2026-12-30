// Évite de refaire ce qui est déjà fait, une fois la fonction améliorée par m_optimize.gp.
//
// 1. Une petite struct ou une valeur T? que la fonction garde pour elle n'a pas besoin de mémoire : chacune de ses parties reçoit un registre.
// 2. Ce que l'on a déjà calculé, ou lu en mémoire et que rien n'a pu changer depuis, sert de nouveau : la longueur d'un tableau, un champ, la
//    recherche d'une clé dans un dictionnaire. Un indice déjà vérifié ne l'est pas une seconde fois.
// 3. Ce qui donne la même chose à chaque tour d'une boucle se fait une seule fois, avant elle.
// 4. Dans une boucle qui n'appelle personne, une variable change de registre : elle peut alors en prendre un que les appels d'avant et d'après
//    auraient effacé, au lieu de rester en mémoire.
//
// Le programme s'arrête toujours à la même vérification : elle est seulement faite moins souvent.
//
// Pour savoir si une écriture peut changer ce qu'une lecture a donné, chacune dit ce qu'elle regarde : voir About dans m_ir.gp.
import m_ir;
import m_registers;

private let MOST_KNOWN = 40;            // ce que l'on retient en même temps
private let MOST_CHANGES = 60;          // une boucle qui écrit à plus d'endroits garde toutes ses lectures
private let MOST_BLOCKS = 30;           // au-delà, on ne cherche plus ce qui a pu changer entre deux endroits
private let MOST_PARTS = 8;             // d'une struct rangée dans des registres

// Change la mémoire à un endroit que l'on connaît.
private method(bool) isWrite(s: Step) { return s is Store or StoreNumber or AddNumber or CountDown; }
// Donne un résultat qui ne dépend que de ses opérandes, et ne peut pas arrêter le programme.
method(bool) isCalculation(s: Step) {
    return match (s) {
        Real, Add, Subtract, Multiply, And, Or, Xor, ShiftLeft, ShiftRight, ShiftZero, MultiplyHigh, MultiplySigned, Negate, Invert,
        LowestBit, HighestBit, RealAdd, RealSubtract, RealMultiply, RealDivide, RealNegate, RealAbsolute, SquareRoot, ToReal, ToWhole, Resize, BitsToReal,
        RealToBits, Address, SetIf, SetIfReal, PairSame, FoundBits => true;
        else => false;
    };
}
method(bool) isDivision(s: Step) { return s is Divide or Modulo or DivideWhole or ModuloWhole; }
method(bool) isBranch(s: Step) { return s is Branch or BranchReal or CountDown; }
private method(bool) isEnd(s: Step) { return s is Jump or Return or Stop; }
// Dit peut-être si une valeur est null, ou de quelle sorte elle est.
private method(bool) isGuard(x: Ins) { return x.step is CountDown || x.step is Branch && x.test is Equal or NotEqual; }

// Cette écriture peut-elle changer ce que donne cette lecture ?
method(bool) touches(w: Ins, l: Ins) {
    if (l.step is Call) { return true; }                // cette fonction peut lire partout, même dans une struct d'ici dont on lui donne l'adresse
    let isTogether = () => {
        let size = abs(w.size); let other = abs(l.size);
        return w.n < l.n + other && l.n < w.n + size;
    };
    if (w.a == l.a && w.b == l.b && (w.b == NONE || w.scale == l.scale)) { return isTogether(); }
    if (w.about is Any && l.about is Any) {
        if (w.a >= 0 || l.a >= 0) { return true; }
        return w.a == l.a;                      // deux emplacements ou deux blocs de données différents ne se touchent pas
    }
    if (w.about is Any) { return w.a >= 0; }    // sinon, un emplacement ou un champ « static » : jamais dans un objet
    if (l.about is Any) { return !isSlot(l.a); }
    let isObject = (a: About) => a is Field or Part;
    if (isObject(w.about) && isObject(l.about)) {
        // Deux objets différents ne se touchent pas : seuls comptent les champs, comptés à partir du début.
        return w.about is Part || l.about is Part || w.b != NONE || l.b != NONE || isTogether();
    }
    if (w.about != l.about) { return false; }
    return !(w.about is Head) || w.b != NONE || l.b != NONE || isTogether();
}

// Combien d'instructions remplissent chaque registre.
private method(int[]) countFillings(r: Routine) {
    let count = [0; r.reals.length];
    for (let p in r.params) { count[p]++; }
    for (let x in r.code) { if (x.to >= 0) { count[x.to]++; } }
    return count;
}
// De même, mais 1 veut dire que sa valeur ne change jamais là où on le lit.
method(int[]) countChanges(r: Routine) {
    let count = countFillings(r);
    countEarly(r, count);
    return count;
}

// Un registre rempli à un seul endroit, mais peut-être lu avant, comme le nombre d'un « int? » d'abord null : dans une boucle, il garde alors la
// valeur du tour d'avant, puis en change. Il compte donc pour deux. Renvoie false s'il n'y en a pas.
method(bool) countEarly(r: Routine, count: int[]) {
    if (!hasReturn(r)) { return false; }
    let reads = EarlyReads { r: r, count: count };
    reads.run();
    return reads.isFound;
}

// Peut-on repasser au même endroit ? Le code rare, rangé à la fin, revient souvent en arrière, mais après l'endroit d'où l'on y est allé.
private method(bool) hasReturn(r: Routine) {
    let places = [NONE; r.depths.length];
    let latest = [0; r.depths.length];          // le dernier endroit d'où l'on va vers cette étiquette
    var now = 0; var isDead = false;
    for (let i, x in r.code) {
        if (i < r.coldAt) { now = i; }
        if (x.step is Label) {
            if (i >= r.coldAt) { now = if (isDead) latest[x.n] else max(now, latest[x.n]); }
            places[x.n] = i;
            isDead = false;
            continue;
        }
        let to = if (x.step is Jump) x.n else if (isBranch(x.step)) x.c else NONE;
        if (to != NONE) {
            if (places[to] != NONE && (places[to] <= now || places[to] >= r.coldAt)) { return true; }
            latest[to] = max(latest[to], now);
        }
        if (isEnd(x.step)) { isDead = true; }
    }
    return false;
}

private struct Way { from: int; at: int; to: int; }             // de cette portion, par cette instruction, vers cette étiquette
private struct EarlyRead { portion: int; register: int; }
private let LASTING = -2;           // rempli avant le premier saut, et donc partout ailleurs

class EarlyReads {
    let r: Routine;
    let count: int[];
    // On n'entre dans une portion que par son début, une étiquette, mais on peut en sortir au milieu. `here` : celle que l'on lit.
    private var here: int = 0;
    private var portions: int = 1;
    private var filled: int[] = [];             // la portion qui remplit chaque registre
    private var places: int[] = [];             // et l'instruction
    private var seen: int[] = [];               // la dernière portion où l'on a noté sa lecture
    private var numbers: int[] = [];            // son numéro, s'il faut le suivre
    private let asked: int[] = [];
    private let reads: EarlyRead[] = [];        // il n'y était pas encore rempli
    private let ways: Way[] = [];
    var isFound: bool = false;

    method run() {
        filled = [NONE; count.length]; places = [NONE; count.length]; seen = [NONE; count.length]; numbers = [NONE; count.length];
        for (let v, n in count) { if (n != 1) { filled[v] = LASTING; } }         // rien à chercher
        for (let p in r.params) { filled[p] = LASTING; }
        let starts = [0; r.depths.length];
        var isDead = false;
        for (let i, x in r.code) {
            if (x.step is Label) {
                if (!isDead) { ways.push(Way { from: here, at: i, to: x.n }); }
                isDead = false;
                here = portions;
                portions++;
                starts[x.n] = here;
                continue;
            }
            read(x.a);
            read(x.b);
            if (readsThird(x.step)) { read(x.c); }
            if (hasList(x.step)) { for (let v in r.lists[x.c]) { read(v); } }
            if (x.to >= 0 && filled[x.to] != LASTING) { places[x.to] = i; filled[x.to] = if (ways.length == 0) LASTING else here; }
            if (x.step is Jump) { ways.push(Way { from: here, at: i, to: x.n }); } else if (isBranch(x.step)) { ways.push(Way { from: here, at: i, to: x.c }); }
            if (isEnd(x.step)) { isDead = true; }
        }
        if (asked.length > 0) { follow(starts); }
    }

    private method read(v: int) {
        if (v < 0) { return; }
        let from = filled[v];
        if (from == LASTING || from == here || seen[v] == here) { return; }
        seen[v] = here;
        if (numbers[v] == NONE) { numbers[v] = asked.length; asked.push(v); }
        reads.push(EarlyRead { portion: here, register: v });
    }

    // Un bit par registre suivi : peut-on arriver au début de cette portion sans l'avoir rempli ?
    private method follow(starts: int[]) {
        let words = (asked.length + 63) / 64;
        let open = [0; portions * words];
        for (let k in 0..<words) { open[k] = -1; }
        let kept = [-1; ways.length * words];           // ce que chaque chemin laisse sans le remplir
        let first = [ways.length; portions];
        for (let w in ways.length - 1..0 by -1) { first[ways[w].from] = w; }
        for (let n, v in asked) {
            let from = max(filled[v], 0);
            for (let w in first[from]..<ways.length) {
                if (ways[w].from != from) { break; }
                if (ways[w].at >= places[v]) { kept[w * words + n / 64] &= ~(1 << n % 64); }
            }
        }
        var isChanged = true;
        while (isChanged) {
            isChanged = false;
            for (let w, way in ways) {
                let to = starts[way.to];
                for (let k in 0..<words) {
                    let old = open[to * words + k];
                    let now = old | (open[way.from * words + k] & kept[w * words + k]);
                    if (now != old) { open[to * words + k] = now; if (to <= way.from) { isChanged = true; } }
                }
            }
        }
        for (let e in reads) {
            let n = numbers[e.register];
            if ((open[e.portion * words + n / 64] >>> n % 64 & 1) != 0) { count[e.register] = 2; isFound = true; }
        }
    }
}
method eachRead(r: Routine, x: Ins, action: (int) => void) {
    if (x.a >= 0) { action(x.a); }
    if (x.b >= 0) { action(x.b); }
    if (readsThird(x.step)) { action(x.c); }
    if (hasList(x.step)) { for (let v in r.lists[x.c]) { action(v); } }
}
method(int[]) countReads(r: Routine) {
    let reads = [0; r.reals.length];
    for (let x in r.code) { eachRead(r, x, v => { reads[v]++; }); }
    return reads;
}

// --- Le plan de la fonction ---

// Des instructions qui se suivent, où l'on n'entre que par le début. Un saut vers l'arrêt du programme n'en termine pas un.
class CodeBlock {
    var code: Ins[] = [];
    let first: int = 0;             // sa place dans la fonction, tant qu'elle n'a pas changé
    var end: int = 0;
    let isCold: bool;
    let isGate: bool = false;       // vide au départ : on y passe pour entrer dans une boucle, et jamais pour y revenir
    let next: int[] = [];
    let before: int[] = [];
    var rank: int = -1;             // dans un ordre où chacun suit ceux qui y mènent, sauf par le retour d'une boucle
    var above: int = -1;            // le dernier par lequel il faut passer pour arriver ici
    var below: int = 0;             // de combien de blocs celui-ci est le dernier par lequel il faut passer
    var mark: int = -1;             // le dernier à qui l'on a demandé ce qui mène à lui
    var isAlways: bool = false;     // chaque tour complet de la boucle que l'on regarde y passe
    var isWild: bool = false;       // change la mémoire n'importe où
    let writes: Ins[] = [];         // ce qu'il y change d'autre
}

class Plan {
    let r: Routine;
    let isReader: bool[];           // cette fonction ne change rien
    let blocks: CodeBlock[] = [];
    let order: int[] = [];          // ceux où l'on peut arriver
    let isEnding: bool[] = [];      // cette étiquette mène, sans retour possible, à l'arrêt du programme
    let places: int[] = [];         // le bloc de chaque étiquette
    var hasLoop: bool = false;
    var givesLast: bool = false;    // un objet y est rendu, juste avant cet arrêt

    // Peut changer la mémoire n'importe où.
    method(bool) isWild(x: Ins) {
        if (x.step is Call) { return x.n >= isReader.length || !isReader[x.n]; }
        return hasList(x.step) || x.step is MoveBytes or FillBytes or Exchange or AddTogether or Order;
    }

    method prepare() {
        shape();
        for (let b in blocks) {
            b.code = r.code.slice(b.first, b.end);
            for (let x in b.code) { if (isWild(x)) { b.isWild = true; } else if (isWrite(x.step)) { b.writes.push(x); } }
        }
    }

    // Les blocs seulement : ni leurs instructions, qui restent dans la fonction, ni ce qu'elles changent en mémoire.
    method shape() {
        findEndings();
        cut();
        arrange();
    }

    private method findEndings() {
        isEnding.pushAll([false; r.depths.length]);
        var isDead = false;
        for (let i in r.code.length - 1..min(r.coldAt, r.code.length) by -1) {
            let x = r.code[i];
            match (x.step) {
                Stop => { isDead = true; }
                Return => { isDead = false; }
                Jump => { isDead = isEnding[x.n]; }
                Branch, BranchReal => { isDead = isDead && isEnding[x.c]; }
                CountDown => { isDead = isDead && isEnding[x.c]; givesLast = givesLast || isDead; }
                Label => { isEnding[x.n] = isDead; }
                else => {}
            }
        }
    }

    private method cut() {
        let isStart = [false; r.depths.length];         // d'une boucle
        // Une étiquette où personne ne va ne coupe rien en deux.
        let isUsed = [false; r.depths.length];
        for (let x in r.code) { if (x.step is Jump) { isUsed[x.n] = true; } else if (isBranch(x.step)) { isUsed[x.c] = true; } }
        places.pushAll([-1; r.depths.length]);
        for (let i, x in r.code) {
            if (i >= r.coldAt) { break; }
            if (x.step is Label) { places[x.n] = i; }
            let to = if (x.step is Jump) x.n else if (isBranch(x.step)) x.c else NONE;
            if (to != NONE && places[to] >= 0) { isStart[to] = true; hasLoop = true; }
        }
        var isNew = true;
        for (let i, x in r.code) {
            let isCold = i >= r.coldAt;
            if (x.step is Label && !isCold && isStart[x.n]) { blocks.push(CodeBlock { isCold: false, isGate: true, first: i, end: i }); isNew = true; }
            if (isNew || x.step is Label && isUsed[x.n] || i == r.coldAt) { blocks.push(CodeBlock { isCold: isCold, first: i, end: i }); }
            blocks.last().end = i + 1;
            if (x.step is Label) { places[x.n] = blocks.length - 1; }
            isNew = isEnd(x.step) || isBranch(x.step) && !isEnding[x.c];
        }
        for (let i, b in blocks) {
            if (b.end > b.first) {
                let x = r.code[b.end - 1];
                if (x.step is Jump) { join(i, places[x.n]); }
                else if (isBranch(x.step) && !isEnding[x.c]) { join(i, places[x.c]); }
                if (isEnd(x.step)) { continue; }
            }
            if (i + 1 < blocks.length) { join(i, i + 1); }
        }
    }
    private method join(from: int, to: int) {
        blocks[from].next.push(to);
        blocks[to].before.push(from);
    }

    // Pour chaque bloc, le dernier par lequel il faut passer.
    private method arrange() {
        let open = [0]; let turn = [0];
        blocks[0].rank = 0;
        while (open.length > 0) {
            let b = blocks[open.last()];
            if (turn.last() == b.next.length) { order.push(open.pop()); turn.pop(); continue; }
            let to = b.next[turn.last()];
            turn[turn.length - 1]++;
            if (blocks[to].rank < 0) { blocks[to].rank = 0; open.push(to); turn.push(0); }
        }
        order.reverse();
        for (let i, b in order) { blocks[b].rank = i; }
        blocks[0].above = 0;
        var isChanged = true;
        while (isChanged) {
            isChanged = false;
            for (let i in order) {
                if (i == 0) { continue; }
                var above = -1;
                for (let p in blocks[i].before) { if (blocks[p].above >= 0) { above = if (above < 0) p else meet(above, p); } }
                if (above != blocks[i].above) { blocks[i].above = above; isChanged = true; }
            }
        }
        for (let i in order) { if (i != 0) { blocks[blocks[i].above].below++; } }
    }
    method(int) meet(a: int, b: int) {
        var x = a; var y = b;
        while (x != y) { if (blocks[x].rank > blocks[y].rank) { x = blocks[x].above; } else { y = blocks[y].above; } }
        return x;
    }

    // Les blocs de la boucle qui commence ici ; [] si l'on y entre par ailleurs.
    method(int[]) bodyOf(h: int) {
        let head = blocks[h];
        if (head.rank < 0 || blocks[h - 1].rank < 0) { return []; }
        let backs = backsOf(h);
        if (backs.length == 0 || head.before.any(p => p != h - 1 && !backs.contains(p) && blocks[p].rank >= 0)) { return []; }
        let body = [h];             // tout ce qui mène au retour en fait partie
        head.mark = h;
        let open = backs.copy();
        while (open.length > 0) {
            let b = open.pop();
            if (blocks[b].mark == h || blocks[b].rank < 0) { continue; }
            blocks[b].mark = h;
            body.push(b);
            open.pushAll(blocks[b].before);
        }
        return body;
    }
    method(int[]) backsOf(h: int) { return blocks[h].before.filter(p => blocks[p].rank >= 0 && meet(h, p) == h); }

    // Les blocs qui arrêtent le programme, à partir de cette étiquette.
    method(int[]) endingFrom(label: int) {
        let all = [places[label]];
        var i = 0;
        while (i < all.length) {
            let b = blocks[all[i]];
            for (let x in b.code) { if (isBranch(x.step) && !all.contains(places[x.c])) { all.push(places[x.c]); } }
            for (let n in b.next) { if (!all.contains(n)) { all.push(n); } }
            i++;
        }
        return all;
    }

    method write() {
        let main: Ins[] = []; let cold: Ins[] = [];
        for (let b in blocks) {
            let out = if (b.isCold) cold else main;
            for (let x in b.code) { if (!(x.step is Nothing)) { out.push(x); } }
        }
        r.setCode(main, cold);
    }
}

// --- Des registres plutôt que de la mémoire ---

private class Part {
    let offset: int;
    var size: int;
    var isReal: bool = false;
    var isFilled: bool = false;
    var isWhole: bool = false;      // on y range parfois ses 8 octets d'un coup
    var small: int = 0;             // et parfois seulement les premiers
    var register: int = NONE;
}

class Splitter {
    let r: Routine;
    private let parts: Part[][] = [];       // pour chaque emplacement
    private let isBad: bool[] = [];         // son adresse est donnée à quelqu'un, ou ses parties se chevauchent

    // Renvoie false s'il n'y avait rien à changer.
    method(bool) run() {
        if (r.slots.length == 0) { return false; }
        for (let _ in r.slots) { parts.push([]); isBad.push(false); }
        for (let x in r.code) {
            if (x.step is CallC && x.n > 0) { isBad[x.n - 1] = true; }
            if (x.step is Return && x.n > 0) { isBad[x.n - 1] = true; }
            if (!isSlot(x.a)) { continue; }
            let s = slotOf(x.a);
            if (!(x.step is Load or Store or StoreNumber or AddNumber) || x.b != NONE) { isBad[s] = true; }
            else if (!isBad[s]) { note(s, x); }
        }
        var isUseful = false;
        for (let s, all in parts) {
            if (all.length > MOST_PARTS || all.any(p => !p.isFilled || p.isReal && p.small > 0)) { isBad[s] = true; }
            for (let i, p in all) { for (let q in all.slice(i + 1)) { if (p.offset < q.offset + q.size && q.offset < p.offset + p.size) { isBad[s] = true; } } }
            if (isBad[s] || all.length == 0) { continue; }
            isUseful = true;
            for (let p in all) { p.register = r.register(p.isReal); }
        }
        if (isUseful) { change(); }
        return isUseful;
    }

    private method note(s: int, x: Ins) {
        let isReal = x.step is Load && r.reals[x.to] || x.step is Store && r.reals[x.c];
        let isFilling = !(x.step is Load);
        if (x.size < 0 || x.size == 4 && !isReal) { isBad[s] = true; return; }
        let known = parts[s].find(p => p.offset == x.n && (p.size == x.size || p.size == 8 && x.size < 4 || x.size == 8 && p.size < 4));
        let p = known ?? Part { offset: x.n, size: x.size };
        if (known == null) { parts[s].push(p); }
        p.size = max(p.size, x.size);
        if (isReal) { p.isReal = true; }
        if (isFilling) { p.isFilled = true; if (x.size == 8) { p.isWhole = true; } }
        if (x.size < 4) { if (p.small != 0 && p.small != x.size) { isBad[s] = true; } p.small = x.size; }
        if (x.step is AddNumber && x.size != 8) { isBad[s] = true; }
    }

    private method change() {
        let count = countFillings(r);
        let reads = countReads(r);
        // Ce qui passe d'une struct à l'autre se copie par morceaux de 8 octets, sans savoir si c'est un nombre à virgule.
        let copied = [false; r.reals.length];       // lu 8 octets à la fois, et rangé une seule fois
        for (let x in r.code) { if (x.step is Load && x.size == 8 && count[x.to] == 1 && reads[x.to] == 1) { copied[x.to] = true; } }
        let stored = [false; r.reals.length];
        for (let x in r.code) { if (x.step is Store && x.size == 8) { stored[x.c] = true; } }
        let partOf = (x: Ins) => if (isSlot(x.a) && !isBad[slotOf(x.a)]) parts[slotOf(x.a)].find(p => p.offset == x.n) else null;
        // Un tel morceau devient un nombre à virgule s'il va dans une partie qui en est un, ou en vient.
        for (let x in r.code) {
            let v = if (x.step is Load) x.to else if (x.step is Store) x.c else NONE;
            if (v == NONE || r.reals[v] || !copied[v] || !stored[v] || x.size != 8) { continue; }
            if (let p = partOf(x) && p.isReal) { r.reals[v] = true; }
        }
        let main: Ins[] = []; let cold: Ins[] = [];
        for (let i, x in r.code) {
            let out = if (i < r.coldAt) main else cold;
            let p = partOf(x) ?? { out.push(x); continue; };
            let to = p.register;
            let bits = if (p.small == 1) 255 else 65535;
            match (x.step) {
                Load => {
                    if (r.reals[x.to] != p.isReal) { out.push(Ins { step: if (p.isReal) Step.RealToBits else Step.BitsToReal, to: x.to, a: to }); }
                    else if (x.size < 4 && p.isWhole) { out.push(Ins { step: Step.And, to: x.to, a: to, n: bits }); }
                    else { out.push(Ins { step: Step.Copy, to: x.to, a: to }); }
                }
                AddNumber => out.push(Ins { step: Step.Add, to: to, a: to, n: x.c });
                StoreNumber => {
                    if (p.isReal) { out.push(Ins { step: Step.Real, to: to, n: x.c, size: x.size }); }
                    else if (x.size < 4 && p.isWhole) {
                        out.push(Ins { step: Step.And, to: to, a: to, n: ~bits });
                        out.push(Ins { step: Step.Or, to: to, a: to, n: x.c & bits });
                    } else { out.push(Ins { step: Step.Number, to: to, n: if (x.size < 4) x.c & bits else x.c }); }
                }
                else => {
                    if (r.reals[x.c] != p.isReal) { out.push(Ins { step: if (p.isReal) Step.BitsToReal else Step.RealToBits, to: to, a: x.c }); }
                    else if (x.size < 4) {
                        var from = to;
                        if (p.isWhole) { out.push(Ins { step: Step.And, to: to, a: to, n: ~bits }); from = r.register(); }
                        out.push(Ins { step: Step.And, to: from, a: x.c, n: bits });
                        if (p.isWhole) { out.push(Ins { step: Step.Or, to: to, a: to, b: from }); }
                    } else { out.push(Ins { step: Step.Copy, to: to, a: x.c }); }
                }
            }
        }
        r.setCode(main, cold);
    }
}

// --- Se servir de ce que l'on sait déjà ---

class Reuser {
    let r: Routine;
    let isReader: bool[];
    let onlySure: bool = false;             // n'enlève que les vérifications inutiles des calculs : le reste viendra plus tard
    private var plan: Plan? = null;
    // Des calculs, des lectures, et des comparaisons dont on sait qu'elles sont fausses ; `to` contient encore le résultat.
    private var known: Ins[] = [];
    private var count: int[] = [];          // combien d'instructions remplissent chaque registre
    private var reads: int[] = [];
    private let names: int[] = [];          // le registre qui remplace celui-ci
    private var isSmall: bool[] = [];       // un nombre qui n'est jamais négatif
    private var fills: Ins[] = [];          // ce qui remplit un registre fixe
    var hasJump: bool = false;              // un test est devenu inutile

    method run() {
        let plan = Plan { r: r, isReader: isReader };
        plan.prepare();
        this.plan = plan;
        count = countChanges(r);
        reads = countReads(r);
        for (let v in 0..<r.reals.length) { names.push(v); }
        findSmall();
        fills = [Ins { step: Step.Nothing }; r.reals.length];
        for (let x in r.code) { if (x.to >= 0) { fills[x.to] = x; } }
        let ends: Ins[][] = [];             // ce que l'on savait à la fin de chaque bloc
        for (let _ in plan.blocks) { ends.push([]); }
        for (let i in plan.order) {
            let b = plan.blocks[i];
            known = [];
            if (i != 0) {
                let above = plan.blocks[b.above];
                above.below--;
                known = if (above.below == 0) ends[b.above] else ends[b.above].copy();
                if (above.below == 0) { ends[b.above] = []; }
                let fact = factAt(i);
                if (b.before.length > 1) { keepLasting(i); }
                if (fact != null) { remember(fact); }
            }
            read(b);
            ends[i] = known;
        }
        plan.write();
        for (let i in 0..<r.code.length) { r.code[i] = renamed(r.code[i]); }
    }

    // Ce que l'on savait à la fin du bloc par lequel il a fallu passer, et que rien n'a pu changer depuis.
    private method keepLasting(i: int) {
        let blocks = plan!.blocks;
        let from = blocks[i].above;
        known = known.filter(k => (k.to < 0 || count[k.to] == 1) && (k.a < 0 || count[k.a] == 1) && (k.b < 0 || count[k.b] == 1)
            && (!(k.step is Call) || r.lists[k.c].all(v => count[v] == 1)));
        let open = blocks[i].before.copy();
        var isWild = false; var seen = 0;
        while (open.length > 0 && !isWild) {
            let p = open.pop();
            if (p == from || blocks[p].mark == i || blocks[p].rank < 0) { continue; }
            blocks[p].mark = i;
            seen++;
            if (blocks[p].isWild || seen > MOST_BLOCKS) { isWild = true; break; }
            for (let w in blocks[p].writes) { forgetTouched(w); }
            open.pushAll(blocks[p].before);
        }
        if (isWild) { forgetMemory(); }
    }

    // La comparaison qui est toujours fausse quand on arrive ici, d'où que l'on vienne ; `known` : ce que l'on savait au-dessus.
    private method(Ins?) factAt(i: int) {
        let blocks = plan!.blocks;
        var all: Ins? = null;
        var isFromAbove = false; var others = 0;
        for (let p in blocks[i].before) {
            if (blocks[p].rank < 0) { continue; }
            if (p == blocks[i].above) { isFromAbove = true; continue; }
            let fact = factFrom(p, i);
            if (fact == null || all != null && all != fact) { return null; }
            all = fact;
            others++;
        }
        if (!isFromAbove) { return all; }
        let fact = factFrom(blocks[i].above, i);
        if (others == 0) { return fact; }
        return if (fact == all || known.any(k => k == all)) all else null;
    }
    private method(Ins?) factFrom(p: int, i: int) {
        let b = plan!.blocks[p];
        if (b.code.length == 0 || b.next.length != 2 || b.next[0] == b.next[1] || !(b.code.last().step is Branch)) { return null; }
        let x = renamed(b.code.last());
        return x with { test: if (b.next[0] == i) opposite(x.test) else x.test, to: NONE, c: NONE };
    }

    private method read(b: CodeBlock) {
        let plan = this.plan!;
        for (let i, old in b.code) {
            let x = renamed(old);
            b.code[i] = x;
            if (onlySure) {
                if (x.step is Branch) {
                    if (isOver(x.test) && answerOf(x) == false) { b.code[i] = Ins { step: Step.Nothing }; } else if (plan.isEnding[x.c]) { remember(x with { to: NONE, c: NONE }); }
                } else if (x.to >= 0) { forget(x.to); }
                continue;
            }
            if (hasList(x.step) && !(x.step is Call)) { forgetMemory(); }
            else if (plan.isWild(x)) { forgetMemory(); }
            else if (isWrite(x.step)) {
                forgetTouched(x);
                if (x.step is Store && x.size == 8) { remember(x with { step: Step.Load, to: x.c, c: NONE }); }
            } else if (x.step is Branch) {
                let answer = answerOf(x);
                if (answer != null && !answer) { b.code[i] = Ins { step: Step.Nothing }; if (!plan.isEnding[x.c]) { hasJump = true; } continue; }
                if (answer != null && !plan.isEnding[x.c]) { b.code[i] = Ins { step: Step.Jump, n: x.c }; hasJump = true; continue; }
                if (plan.isEnding[x.c]) { remember(x with { to: NONE, c: NONE }); }
            } else if (x.step is Copy) {
                if (count[x.to] == 1 && r.reals[x.to] == r.reals[x.a] && (count[x.a] == 1 || isReadHere(b, i, x))) { names[x.to] = x.a; b.code[i] = Ins { step: Step.Nothing }; continue; }
            } else if (isCalculation(x.step) || isDivision(x.step) || x.step is Number && (x.n > 0x7FFFFFFF || x.n < -0x80000000) || x.step is Load && !(x.about is Fresh) || x.step is Call && x.to >= 0) {
                let before = find(x);
                if (before != null) {
                    if (count[x.to] == 1 && count[before] == 1) { names[x.to] = before; b.code[i] = Ins { step: Step.Nothing }; continue; }
                    if (before == x.to) { b.code[i] = Ins { step: Step.Nothing }; continue; }
                    b.code[i] = Ins { step: Step.Copy, to: x.to, a: before };
                    forget(x.to);
                    continue;
                }
                forget(x.to);
                if (x.to != x.a && x.to != x.b && !(x.step is Call && r.lists[x.c].contains(x.to))) { remember(x); }
                continue;
            }
            if (x.to >= 0) { forget(x.to); }
        }
    }

    // Tout ce qui lit cette copie est-il ici, avant que l'original ne change ?
    private method(bool) isReadHere(b: CodeBlock, from: int, copy: Ins) {
        var n = 0;
        for (let k in from + 1..<b.code.length) {
            let x = b.code[k];
            eachRead(r, x, v => { if (v == copy.to) { n++; } });
            if (x.to == copy.a) { break; }
        }
        return n == reads[copy.to];
    }

    private method(int) name(v: int) {
        var to = v;
        while (to >= 0 && names[to] != to) { to = names[to]; }
        return to;
    }
    private method(Ins) renamed(old: Ins) {
        var x = old;
        if (x.a >= 0) { x.a = name(x.a); }
        if (x.b >= 0) { x.b = name(x.b); }
        if (readsThird(x.step)) { x.c = name(x.c); }
        if (hasList(x.step)) {
            let list = r.lists[x.c];
            for (let k in 0..<list.length) { list[k] = name(list[k]); }
        }
        return x;
    }

    private method(int?) find(x: Ins) {
        for (let k in known) {
            if (k.a == x.a && k.step == x.step && k.b == x.b && k.n == x.n && k.size == x.size && k.scale == x.scale && k.test == x.test
                && r.reals[k.to] == r.reals[x.to] && (!(x.step is Call) || r.lists[k.c] == r.lists[x.c])) { return k.to; }
        }
        return null;
    }
    private method remember(x: Ins) {
        if (known.length == MOST_KNOWN) { known.removeAt(0); }
        known.push(x);
    }
    // Ce registre change.
    private method forget(v: int) {
        if (count[v] == 1) { return; }
        for (let i in known.length - 1..0 by -1) { if (known[i].to == v || known[i].a == v || known[i].b == v || known[i].step is Call && r.lists[known[i].c].contains(v)) { known.removeAt(i); } }
    }
    private method forgetTouched(w: Ins) {
        for (let i in known.length - 1..0 by -1) { if ((known[i].step is Load or Call) && touches(w, known[i])) { known.removeAt(i); } }
    }
    private method forgetMemory() {
        for (let i in known.length - 1..0 by -1) { if (known[i].step is Load or Call) { known.removeAt(i); } }
    }

    // --- Les comparaisons dont on connaît la réponse ---

    // Un bit pour chaque réponse possible : plus petit, égal, plus grand.
    private method(int) sidesOf(t: Test) {
        return match (t) {
            Less, Below => 1; Equal => 2; Greater, Above => 4; LessEqual, BelowEqual => 3; NotEqual => 5; GreaterEqual, AboveEqual => 6;
            else => 0;          // voir staysInside
        };
    }
    private method(bool) isSigned(t: Test) { return t is Less or Greater or LessEqual or GreaterEqual; }
    private method(bool) isUnsigned(t: Test) { return t is Below or Above or BelowEqual or AboveEqual; }

    // null si l'on ne sait pas.
    private method(bool?) answerOf(x: Ins) {
        if (isOver(x.test)) { return if (staysInside(x)) x.test is AddFits or SubFits or MulFits else null; }
        var sides = 7;
        // Un indice qui n'est jamais négatif, et plus petit qu'une longueur : les deux sortes de comparaison donnent alors la même réponse.
        let isPlain = isUnsigned(x.test) && x.a >= 0 && isSmall[x.a];
        for (let k in known) {
            if (!(k.step is Branch) || k.a != x.a || isOver(k.test)) { continue; }
            if (k.b == x.b && k.n == x.n) {
                if (isSigned(k.test) && isUnsigned(x.test)) {
                    // Plus petit que la longueur, donc que ce nombre sans signe ; l'inverse ne dit rien.
                    if (isPlain && (sidesOf(k.test) & 6) == 6) { sides &= 1; }
                    continue;
                }
                if (isUnsigned(k.test) && isSigned(x.test)) { continue; }
                sides &= ~sidesOf(k.test);
            } else if (k.b == NONE && x.b == NONE && isPlain && k.test is GreaterEqual && k.n <= x.n) { sides &= 1; }
        }
        let wanted = sidesOf(x.test);
        if ((wanted & sides) == 0) { return false; }
        return if ((sides & ~wanted) == 0) true else null;
    }

    // Est-on sûr que ce calcul ne dépasse pas ce que contient un int ? Après « if (n < 2) { return n; } », n - 1 existe toujours ; et tant que i est
    // plus petit que la fin d'une boucle, i + 1 aussi.
    private method(bool) staysInside(x: Ins) {
        if (known.any(k => k.step is Branch && k.a == x.a && k.b == x.b && k.n == x.n && k.test == (if (x.test is AddOver or SubOver or MulOver) x.test else opposite(x.test)))) { return true; }
        let isLess = x.test is SubOver or SubFits;
        if (x.a < 0 || x.test is MulOver or MulFits || x.n == 1 << 63) { return false; }
        if (x.b != NONE) { return isNear(x.a, 4) && isNear(x.b, 4); }
        let n = if (isLess) -x.n else x.n;
        if (n > -(1 << 62) && n < 1 << 62 && isNear(x.a, 4)) { return true; }
        for (let k in known) {
            if (!(k.step is Branch) || k.a != x.a) { continue; }
            let isFine = match (k.test) {           // k est toujours faux ici
                Less, LessEqual => n < 0 && k.b == NONE && !isTooFar(Step.Add, k.n, n) || n == -1 && k.test is LessEqual;
                Greater, GreaterEqual => n > 0 && k.b == NONE && !isTooFar(Step.Add, k.n, n) || n == 1 && k.test is GreaterEqual;
                else => false;
            };
            if (isFine) { return true; }
        }
        return false;
    }

    // Un nombre loin des limites d'un int, dans un sens comme dans l'autre : l'un des précédents, un peu plus grand ou plus petit.
    private method(bool) isNear(v: int, steps: int) {
        if (isSmall[v]) { return true; }
        let x = fills[v];
        if (steps == 0 || count[v] != 1 || x.to != v) { return false; }
        return (x.step is Add or Subtract) && x.b == NONE && isModest(x.n) && isNear(name(x.a), steps - 1);
    }

    // Les nombres qui partent de 0 ou plus, et n'avancent que de peu à la fois : il leur faudrait des années pour devenir négatifs.
    private method findSmall() {
        isSmall = [true; r.reals.length];
        for (let p in r.params) { isSmall[p] = false; }
        var isChanged = true;
        while (isChanged) {
            isChanged = false;
            for (let x in r.code) {
                if (x.to < 0 || !isSmall[x.to]) { continue; }
                let isFine = match (x.step) {
                    Number => x.n >= 0 && x.n < 1 << 60;
                    Copy => isSmall[x.a];
                    Add => isSmall[x.a] && x.b == NONE && x.n >= 0 && x.n <= 16;
                    And => x.b == NONE && x.n >= 0 && x.n < 1 << 60;
                    ShiftRight, ShiftZero => isSmall[x.a];
                    Load => x.size is 1 or 2 or 4;
                    SetIf, SetIfReal => true;
                    else => false;
                };
                if (!isFine) { isSmall[x.to] = false; isChanged = true; }
            }
        }
    }
}

// --- Sortir des boucles ce qui n'y change pas ---

// Jusqu'où l'on est sûr de soi, en suivant le premier tour d'une boucle.
private let EXACT = 0;              // rien ne s'est encore passé que l'on ne sorte pas : une vérification peut sortir
private let CERTAIN = 1;            // l'instruction se fait à coup sûr
private let TYPED = 2;              // peut-être pas, mais l'objet qu'elle regarde existe bien
private let UNSURE = 3;             // peut-être même pas

class Mover {
    let r: Routine;
    let isReader: bool[];
    private var blocks: CodeBlock[] = [];
    private var isEnding: bool[] = [];
    private var count: int[] = [];
    private var given: int[] = [];          // combien d'instructions de la boucle remplissent chaque registre
    private let writes: Ins[] = [];         // ce qu'elle change en mémoire
    private var isWildLoop: bool = false;
    private let needs: int[][int] = [];     // les registres que lit un arrêt du programme
    private var hasMoved: bool = false;

    // Renvoie false s'il n'y avait rien à changer.
    method(bool) run() {
        let plan = Plan { r: r, isReader: isReader };
        plan.prepare();
        if (!plan.hasLoop) { return false; }
        blocks = plan.blocks;
        isEnding = plan.isEnding;
        count = countChanges(r);
        given = [0; r.reals.length];
        for (let h in blocks.length - 1..1 by -1) { if (blocks[h - 1].isGate) { improve(plan, h); } }      // la plus petite d'abord
        if (hasMoved) { plan.write(); }
        return hasMoved;
    }

    private method improve(plan: Plan, h: int) {
        let body = plan.bodyOf(h);
        if (body.length == 0) { return; }
        let backs = plan.backsOf(h);
        isWildLoop = false;
        writes.clear();
        for (let b in body) {
            blocks[b].isAlways = false;
            for (let x in blocks[b].code) { if (x.to >= 0) { given[x.to]++; } }
            if (blocks[b].isWild) { isWildLoop = true; }
            writes.pushAll(blocks[b].writes);
        }
        if (writes.length > MOST_CHANGES) { isWildLoop = true; }
        // Les blocs par lesquels passe chaque tour, dans l'ordre.
        var last = backs[0];
        for (let b in backs) { last = plan.meet(last, b); }
        let path: int[] = [];
        while (last != h) { path.push(last); last = blocks[last].above; }
        path.push(h);
        path.reverse();
        for (let b in path) { blocks[b].isAlways = true; }
        top = h;
        goal = path.last();
        let hasHidden = body.any(b => !blocks[b].isAlways && hasGuard(b));
        var trust = EXACT;
        for (let k, b in path) {
            if (k > 0 && blocks[b].before.length > 1) { trust = max(trust, if (hasHidden) UNSURE else TYPED); }
            trust = follow(plan, b, blocks[h - 1], trust);
        }
        for (let b in body) { if (!blocks[b].isAlways && !blocks[b].isCold) { follow(plan, b, blocks[h - 1], UNSURE); } }
        for (let b in body) { for (let x in blocks[b].code) { if (x.to >= 0) { given[x.to] = 0; } } }
    }

    // Ce bloc peut-il quitter la boucle, ou arrêter le programme, parce qu'une valeur est null ou d'une autre sorte ?
    private method(bool) hasGuard(b: int) {
        for (let x in blocks[b].code) { if (isGuard(x) && (isEnding[x.c] || isLeaving(b))) { return true; } }
        return false;
    }

    // Une fois passé ce test, sait-on ce qu'il a répondu ? Oui si l'un des deux côtés quitte la boucle, ou ne mène à la fin du tour qu'en repassant ici,
    // comme un « continue » d'une boucle plus petite.
    private method(bool) isLeaving(b: int) {
        let next = blocks[b].next;
        if (next.any(n => blocks[n].mark != blocks[b].mark)) { return true; }
        if (b == goal || next.length < 2) { return false; }
        isLost = false;
        return leadsToGoal(next[0], b) != leadsToGoal(next[1], b) || isLost;
    }
    private var top: int = 0;           // où commence un tour, et le dernier bloc par lequel il passe toujours
    private var goal: int = 0;
    private var isLost: bool = false;   // la boucle est trop grande pour le savoir
    private method(bool) leadsToGoal(from: int, except: int) {
        let open = [from];
        let seen = [from];
        while (open.length > 0) {
            let b = open.pop();
            if (b == goal) { return true; }
            if (b == except || b == top) { continue; }
            if (seen.length > MOST_BLOCKS) { isLost = true; return false; }
            for (let n in blocks[b].next) { if (blocks[n].mark == blocks[top].mark && !seen.contains(n)) { seen.push(n); open.push(n); } }
        }
        return false;
    }

    // Sort de ce bloc ce qui peut l'être, et dit de quoi l'on est encore sûr ensuite.
    private method(int) follow(plan: Plan, at: int, gate: CodeBlock, start: int) {
        let b = blocks[at];
        var trust = start;
        for (let i, x in b.code) {
            if (isBranch(x.step)) {
                let isCheck = isEnding[x.c];
                if (!isCheck && !isLeaving(at)) { continue; }           // la suite est la même des deux côtés
                if (isCheck && trust == EXACT && isStill(x) && needsOf(plan, x.c).all(v => given[v] == 0)) { move(b, i, gate); continue; }
                trust = if (isGuard(x)) UNSURE else max(trust, TYPED);
                continue;
            }
            if (hasList(x.step)) { trust = max(trust, TYPED); continue; }        // elle peut arrêter le programme
            if (plan.isWild(x) || isWrite(x.step)) { trust = max(trust, CERTAIN); continue; }
            if (x.to >= 0 && count[x.to] == 1 && isStill(x) && canMove(x, trust)) { move(b, i, gate); }
        }
        return trust;
    }

    private method(bool) isStill(x: Ins) { return (x.a < 0 || given[x.a] == 0) && (x.b < 0 || given[x.b] == 0); }

    private method(bool) canMove(x: Ins, trust: int) {
        if (x.step is Real) { return true; }
        if (x.step is Load) {
            if (x.about is Fresh || isWildLoop || writes.any(w => touches(w, x))) { return false; }
            if (trust <= CERTAIN || x.a < 0 && x.b == NONE) { return true; }
            return trust == TYPED && x.b == NONE && x.about is Head or Field;
        }
        if (trust == UNSURE) { return false; }
        if (x.step is Address) { return x.b != NONE; }          // les autres se refont pour rien
        return isCalculation(x.step) || isDivision(x.step) && (trust <= CERTAIN || x.b == NONE);
    }

    private method move(b: CodeBlock, i: int, gate: CodeBlock) {
        let x = b.code[i];
        gate.code.push(x);
        b.code[i] = Ins { step: Step.Nothing };
        if (x.to >= 0) { given[x.to]--; }
        hasMoved = true;
    }

    // Les registres dont se sert l'arrêt du programme qui commence à cette étiquette.
    private method(int[]) needsOf(plan: Plan, label: int) {
        let found = needs[label];
        if (found != null) { return found; }
        let all: int[] = [];
        for (let b in plan.endingFrom(label)) { for (let x in blocks[b].code) { eachRead(r, x, v => all.push(v)); } }
        needs[label] = all;
        return all;
    }
}

// --- Un registre le temps d'une boucle ---

private method(bool) isCall(s: Step) { return s is Call or CallAt or CallC or System; }

class Keeper {
    let r: Routine;
    let isReader: bool[];
    private var plan: Plan? = null;
    private var blocks: CodeBlock[] = [];
    private let ranks: int[] = [];          // le bit de chaque registre qui sert dans une telle boucle et ailleurs, ou -1
    private let shared: int[] = [];         // et l'inverse
    private let needs: int[][int] = [];     // de même pour ceux que lit un arrêt du programme
    private let sources: int[][] = [];      // les blocs qui sautent à chaque étiquette
    private let starts: int[][] = [];       // pour chaque bloc, ceux dont la valeur sert encore au début
    private let ends: int[][] = [];         // et à la fin

    method run() {
        let plan = Plan { r: r, isReader: isReader };
        plan.prepare();
        this.plan = plan;
        blocks = plan.blocks;
        if (!plan.hasLoop || !plan.order.any(b => hasCall(b))) { return; }
        // Les plus grandes boucles sans appel.
        let loops: int[][] = [];
        let isTaken = [false; blocks.length];
        for (let h in 1..<blocks.length) {
            if (!blocks[h - 1].isGate || isTaken[h]) { continue; }
            let body = plan.bodyOf(h);
            if (body.length == 0 || body.any(b => hasCall(b))) { continue; }
            for (let b in body) { isTaken[b] = true; }
            loops.push(body);
        }
        if (loops.length == 0) { return; }
        findShared(loops);
        if (shared.length == 0) { return; }
        for (let _ in r.depths) { sources.push([]); }
        for (let i, b in blocks) {
            for (let x in b.code) { if (x.step is Jump) { sources[x.n].push(i); } else if (isBranch(x.step)) { sources[x.c].push(i); } }
        }
        findLives();
        let isCrossing = findCrossing();
        let extra: Ins[] = [];              // des bouts de chemin entre une boucle et la suite
        for (let body in loops) { keep(body, isCrossing, extra); }
        plan.write();
        if (extra.length > 0) { r.setCode(r.code.slice(0, r.coldAt) + extra, r.code.slice(r.coldAt)); }
    }

    private method(bool) hasCall(b: int) { return !blocks[b].isCold && blocks[b].code.any(x => isCall(x.step)); }

    // Les registres que l'on lit ou remplit ici, avec ceux dont a besoin l'arrêt du programme.
    private method eachUse(x: Ins, action: (int) => void) {
        eachRead(r, x, action);
        if (isBranch(x.step) && plan!.isEnding[x.c]) { for (let v in needsOf(x.c)) { action(v); } }
    }
    private method(int[]) needsOf(label: int) {
        let found = needs[label];
        if (found != null) { return found; }
        let all: int[] = [];
        for (let b in plan!.endingFrom(label)) { for (let x in blocks[b].code) { eachRead(r, x, v => { if (!all.contains(v)) { all.push(v); } }); } }
        needs[label] = all;
        return all;
    }

    private method findShared(loops: int[][]) {
        let where = [-1; blocks.length];
        for (let i, body in loops) { for (let b in body) { where[b] = i; } }
        let seen = [-2; r.reals.length];        // -1 : hors de ces boucles
        ranks.pushAll([-1; r.reals.length]);
        for (let p in r.params) { seen[p] = -1; }
        for (let i in plan!.order) {
            let note = (v: int) => {
                if (seen[v] == -2) { seen[v] = where[i]; }
                else if (seen[v] != where[i] && ranks[v] < 0 && r.numbers[v] == null) { ranks[v] = shared.length; shared.push(v); }
            };
            for (let x in blocks[i].code) { eachUse(x, note); if (x.to >= 0) { note(x.to); } }
        }
    }

    private method findLives() {
        let words = (shared.length + 63) / 64;
        for (let _ in blocks) { starts.push([]); ends.push([]); }
        let order = plan!.order;
        let kept: int[][] = []; let used: int[][] = [];
        for (let _ in blocks) { kept.push([]); used.push([]); }
        for (let i in order) {
            starts[i] = [0; words]; ends[i] = [0; words]; kept[i] = [-1; words]; used[i] = [0; words];
            for (let k in blocks[i].code.length - 1..0 by -1) {
                let x = blocks[i].code[k];
                if (x.to >= 0 && ranks[x.to] >= 0) { clear(kept[i], ranks[x.to]); clear(used[i], ranks[x.to]); }
                eachUse(x, v => { if (ranks[v] >= 0) { set(used[i], ranks[v]); } });
            }
        }
        var isChanged = true;
        while (isChanged) {
            isChanged = false;
            for (let n in order.length - 1..0 by -1) {
                let i = order[n];
                for (let next in blocks[i].next) { for (let w in 0..<words) { ends[i][w] |= starts[next][w]; } }
                for (let w in 0..<words) {
                    let all = ends[i][w] & kept[i][w] | used[i][w];
                    if (all != starts[i][w]) { starts[i][w] = all; isChanged = true; }
                }
            }
        }
    }
    private method set(bits: int[], n: int) { bits[n >> 6] |= 1 << (n & 63); }
    private method clear(bits: int[], n: int) { bits[n >> 6] &= ~(1 << (n & 63)); }
    private method(bool) has(bits: int[], n: int) { return (bits[n >> 6] >> (n & 63) & 1) == 1; }

    // Ceux dont la valeur doit survivre à un appel.
    private method(int[]) findCrossing() {
        let all = [0; (shared.length + 63) / 64];
        for (let i in plan!.order) {
            if (!hasCall(i)) { continue; }
            let now = ends[i].copy();
            for (let k in blocks[i].code.length - 1..0 by -1) {
                let x = blocks[i].code[k];
                if (x.to >= 0 && ranks[x.to] >= 0) { clear(now, ranks[x.to]); }
                if (isCall(x.step)) { for (let w, bits in now) { all[w] |= bits; } }
                eachUse(x, v => { if (ranks[v] >= 0) { set(now, ranks[v]); } });
            }
        }
        return all;
    }

    private method keep(body: int[], isCrossing: int[], extra: Ins[]) {
        let isInside = (b: int) => body.contains(b);
        let news: int[int] = [];                // le registre de chacun, le temps de la boucle
        let changed: int[] = [];                // ceux que la boucle change
        let endings: int[] = [];                // les arrêts du programme auxquels elle mène
        let isKept: bool[int] = [];             // ceux qui gardent le leur
        for (let b in body) {
            for (let x in blocks[b].code) {
                if (isBranch(x.step) && plan!.isEnding[x.c]) {
                    let all = plan!.endingFrom(x.c);
                    // Si d'autres y mènent aussi, il attend chaque valeur là où elle est pour tout le monde.
                    let isOwn = all.all(e => blocks[e].code[0].step is Label && sources[blocks[e].code[0].n].all(s => body.contains(s) || all.contains(s)));
                    if (isOwn) { for (let e in all) { if (!endings.contains(e)) { endings.push(e); } } }
                    else { for (let v in needsOf(x.c)) { isKept[v] = true; } }
                }
            }
        }
        let note = (v: int) => {
            if (ranks[v] >= 0 && has(isCrossing, ranks[v]) && !news.contains(v) && !isKept.contains(v)) { news[v] = r.register(r.reals[v]); }
        };
        for (let b in body) {
            for (let x in blocks[b].code) {
                eachUse(x, note);
                if (x.to >= 0) { note(x.to); if (news.contains(x.to) && !changed.contains(x.to)) { changed.push(x.to); } }
            }
        }
        if (news.length == 0) { return; }
        for (let v, new in news) { if (has(starts[body[0]], ranks[v])) { blocks[body[0] - 1].code.push(Ins { step: Step.Copy, to: new, a: v }); } }
        let renamed = (v: int) => if (v < 0) v else news[v] ?? v;
        for (let b in body + endings) {
            let code = blocks[b].code;
            for (let i, x in code) {
                code[i] = x with { to: renamed(x.to), a: renamed(x.a), b: renamed(x.b), c: if (readsThird(x.step)) renamed(x.c) else x.c };
                if (hasList(x.step)) { r.lists.push(r.lists[x.c].map(renamed)); code[i].c = r.lists.length - 1; }
            }
        }
        // En sortant, chaque variable que la boucle a changée retrouve son registre.
        for (let b in body) {
            for (let k, to in blocks[b].next) {
                if (isInside(to)) { continue; }
                let back: Ins[] = [];
                for (let v in changed) { if (has(starts[to], ranks[v])) { back.push(Ins { step: Step.Copy, to: v, a: news[v]! }); } }
                if (back.length == 0) { continue; }
                let code = blocks[b].code;
                let last = code.last();
                if (last.step is Jump) { code.insertAll(code.length - 1, back); }
                else if (isBranch(last.step) && !plan!.isEnding[last.c] && k == 0) {        // seulement si l'on saute
                    r.depths.push(max(r.depths[last.c], 0));
                    let label = r.depths.length - 1;
                    extra.push(Ins { step: Step.Label, n: label });
                    extra.pushAll(back);
                    extra.push(Ins { step: Step.Jump, n: last.c });
                    code[code.length - 1].c = label;
                } else { code.pushAll(back); }
            }
        }
    }
}
