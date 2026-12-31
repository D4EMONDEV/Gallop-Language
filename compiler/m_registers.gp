// Donne à chaque registre imaginaire d'une fonction un vrai registre, ou une place en mémoire s'il n'en reste pas.
//
// 1. Pour chaque registre, on cherche les moments où sa valeur sert encore : du calcul qui la donne à la dernière instruction qui la lit.
// 2. Les plus utilisés, surtout dans les boucles, choisissent d'abord un registre libre pendant tous ces moments.
//
// Un calcul dont personne ne lit le résultat est retiré.
import m_ir;
import m_machine;

let NOWHERE = -1_000_000;
let WRITTEN = -2_000_000;       // WRITTEN - n : un nombre à virgule écrit dans le programme, le n-ième de `written`, lu là où il est

private class Zone {
    let first: int;
    var last: int = 0;
    let next: int[] = [];       // où l'on peut aller ensuite
    var weight: int = 1;
    var uses: int[] = [];       // un bit par registre qui sert dans plusieurs zones
    var defines: int[] = [];
    var before: int[] = [];     // ceux dont la valeur sert encore au début
    var after: int[] = [];      // et à la fin
}

method(bool) hasList(s: Step) { return s is Call or CallAt or CallC or System; }
method(bool) readsThird(s: Step) { return s is Store or MoveBytes or FillBytes or Exchange or AddTogether; }

// Ce que l'on peut retirer si le résultat ne sert pas.
private method(bool) isPure(s: Step) {
    return match (s) {
        Call, CallAt, CallC, System, Store, StoreNumber, AddNumber, Exchange, AddTogether, Order, CountDown, MoveBytes, FillBytes, Label, Jump, Branch, BranchReal, Return, Stop, Mark => false;
        else => true;
    };
}

class Allocator {
    let r: Routine;
    let cpu: Cpu;
    let windows: int[] = [];        // les registres des premiers arguments d'une fonction de Windows
    let homes: int[] = [];          // un registre, ou -1 - n : l'emplacement n de la mémoire
    let dead: bool[] = [];          // les instructions retirées
    let spills: int[] = [];         // pour chaque emplacement ajouté, ses moments occupés
    var spillCount: int = 0;
    let written: int[] = [];        // les bits de ces nombres
    let used: bool[] = [];          // les registres entiers qui servent
    let isWide: bool[] = [];        // ce registre contient deux nombres : voir m_pairs.gp

    private let zones: Zone[] = [];
    private let zoneAt: int[] = []; // la zone de chaque étiquette
    private let ranks: int[] = [];  // le bit de chaque registre, -1 s'il ne sert que dans une zone
    private let shared: int[] = []; // et l'inverse
    // Les moments où chaque registre est occupé : une liste par registre, dont chaque morceau montre le suivant.
    private let heads: int[] = [];
    private let starts: int[] = [];
    private let ends: int[] = [];
    private let nexts: int[] = [];
    private let until: int[] = [];
    let arrives: bool[] = [];           // ce paramètre sert dès le début, avant de changer
    private let weights: int[] = [];
    private let origins: int[] = [];    // l'instruction Real qui remplit ce registre, si c'est la seule ; -1 : aucune encore, -2 : une autre
    private let filling: int[] = [];    // le poids de la zone qui le remplit
    private let deepest: int[] = [];    // le plus grand poids d'une zone qui le lit
    // Les registres qu'il serait bon de partager, pour éviter une copie.
    private let friends: int[] = [];
    private let others: int[] = [];
    private let wishes: int[] = [];
    private let foes: int[][int] = [];      // ceux qu'il vaut mieux ne pas partager, au contraire : voir les calculs vérifiés, dans cut
    private let isPinned: bool[] = [];

    method run() {
        let count = r.reals.length;
        homes.pushAll([NOWHERE; count]);
        dead.pushAll([false; r.code.length]);
        used.pushAll([false; cpu.split]);
        ranks.pushAll([-1; count]);
        heads.pushAll([-1; count]);
        until.pushAll([-1; count]);
        weights.pushAll([0; count]);
        origins.pushAll([-1; count]);
        filling.pushAll([0; count]);
        deepest.pushAll([0; count]);
        friends.pushAll([-1; count]);
        others.pushAll([-1; count]);
        wishes.pushAll([-1; count]);
        isPinned.pushAll([false; count]);
        for (let v in r.pinned) { isPinned[v] = true; }
        findWides();
        for (let p in r.params) { origins[p] = -2; }        // rempli dès le début
        findZones();
        findShared();
        findLives();
        cut();
        choose();
    }

    private method findWides() {
        isWide.pushAll([false; r.reals.length]);
        var isFound = false;
        for (let x in r.code) {
            if (x.step is Pair or PairAdd or PairSubtract or PairAnd or PairOr or PairXor or PairLeft or PairRight or PairSame || x.size == 16 && x.to >= 0 && r.reals[x.to]) {
                isWide[x.to] = true;
                isFound = true;
            }
        }
        while (isFound) {
            isFound = false;
            for (let x in r.code) { if (x.step is Copy && isWide[x.a] && !isWide[x.to]) { isWide[x.to] = true; isFound = true; } }
        }
    }

    // --- Où chaque valeur sert ---

    private method findZones() {
        zoneAt.pushAll([-1; r.depths.length]);
        var isNew = true;
        for (let i in 0..<r.code.length) {
            let s = r.code[i].step;
            if (isNew || s is Label) {
                if (zones.length > 0) { zones.last().last = i - 1; }
                zones.push(Zone { first: i });
                isNew = false;
            }
            if (s is Label) {
                let label = r.code[i].n;
                zoneAt[label] = zones.length - 1;
                zones.last().weight = weightOf(r.depths[label]);
            } else if (i == zones.last().first && i > 0) { zones.last().weight = zones[zones.length - 2].weight; }
            isNew = s is Jump or Branch or BranchReal or CountDown or Return or Stop;
        }
        if (zones.length > 0) { zones.last().last = r.code.length - 1; }
        for (let i, z in zones) {
            let s = r.code[z.last].step;
            if (s is Jump) { z.next.push(zoneAt[r.code[z.last].n]); }
            else if (s is Branch or BranchReal or CountDown) { z.next.push(zoneAt[r.code[z.last].c]); }
            if (!(s is Jump or Return or Stop) && i + 1 < zones.length) { z.next.push(i + 1); }
        }
    }

    private method(int) weightOf(depth: int) {
        return if (depth < 0) 1 else match (depth) { 0 => 10; 1 => 100; 2 => 1000; 3 => 10000; else => 100000; };
    }

    private method findShared() {
        let seen = [-1; ranks.length];
        let filled = [-1; ranks.length];
        let note = (v: int, zone: int) => {
            if (seen[v] == -1) { seen[v] = zone; }
            else if (seen[v] != zone && ranks[v] < 0) { ranks[v] = shared.length; shared.push(v); }
        };
        // Si la fonction commence par une boucle, sa première zone revient sur elle-même : les paramètres viennent d'avant.
        let isLoop = r.code.length > 0 && r.code[0].step is Label;
        for (let p in r.params) { note(p, if (isLoop) -2 else 0); }
        for (let i, z in zones) {
            for (let at in z.first..z.last) {
                let x = r.code[at];
                if (x.a >= 0) { note(x.a, i); }
                if (x.b >= 0) { note(x.b, i); }
                if (readsThird(x.step)) { note(x.c, i); }
                if (hasList(x.step)) { for (let v in r.lists[x.c]) { if (r.numbers[v] == null) { note(v, i); } } }
                if (x.to >= 0) {
                    // Lu ici avant d'y être rempli : dans une boucle, il vient du tour d'avant.
                    if (seen[x.to] == i && filled[x.to] != i && comesBack(i)) { note(x.to, -3); }
                    note(x.to, i);
                    filled[x.to] = i;
                }
            }
        }
    }

    // Peut-on repasser par cette zone ?
    private method(bool) comesBack(zone: int) {
        if (lastAsked == zone) { return lastAnswer; }
        lastAsked = zone;
        lastAnswer = false;
        let seen = [false; zones.length];
        let open = zones[zone].next.copy();
        while (open.length > 0) {
            let i = open.pop();
            if (i == zone) { lastAnswer = true; break; }
            if (seen[i]) { continue; }
            seen[i] = true;
            open.pushAll(zones[i].next);
        }
        return lastAnswer;
    }
    private var lastAsked: int = -1;
    private var lastAnswer: bool = false;

    private method findLives() {
        let words = (shared.length + 63) / 64;
        if (words == 0) { return; }
        for (let z in zones) {
            z.uses = [0; words]; z.defines = [0; words]; z.before = [0; words]; z.after = [0; words];
            for (let at in z.first..z.last) {
                let x = r.code[at];
                if (x.a >= 0) { reads(z, x.a); }
                if (x.b >= 0) { reads(z, x.b); }
                if (readsThird(x.step)) { reads(z, x.c); }
                if (hasList(x.step)) { for (let v in r.lists[x.c]) { if (r.numbers[v] == null) { reads(z, v); } } }
                if (x.to >= 0 && ranks[x.to] >= 0) { z.defines[ranks[x.to] >> 6] |= 1 << (ranks[x.to] & 63); }
            }
            for (let w in 0..<words) { z.before[w] = z.uses[w]; }
        }
        var isChanged = true;
        while (isChanged) {
            isChanged = false;
            for (let i in zones.length - 1..0 by -1) {
                let z = zones[i];
                for (let next in z.next) {
                    let other = zones[next];
                    for (let w in 0..<words) {
                        let more = other.before[w] & ~z.after[w];
                        if (more == 0) { continue; }
                        z.after[w] |= more;
                        let entering = z.after[w] & ~z.defines[w] | z.uses[w];
                        if (entering != z.before[w]) { z.before[w] = entering; isChanged = true; }
                    }
                }
            }
        }
    }

    private method reads(z: Zone, v: int) {
        let rank = ranks[v];
        if (rank >= 0 && (z.defines[rank >> 6] >> (rank & 63) & 1) == 0) { z.uses[rank >> 6] |= 1 << (rank & 63); }
    }

    // Chaque instruction occupe trois moments : 3i, où elle lit ; 3i + 1, où un appel change des registres ; 3i + 2, où elle écrit.
    private method cut() {
        for (let i in zones.length - 1..0 by -1) {
            let z = zones[i];
            forEach(z.after, v => { until[v] = z.last * 3 + 2; });
            for (let at in z.last..z.first by -1) {
                let x = r.code[at];
                if (x.to >= 0) {
                    if (until[x.to] >= 0) { occupy(x.to, at * 3 + 2); }
                    else if (isPure(x.step) && !isPinned[x.to]) { dead[at] = true; continue; }
                    else { until[x.to] = at * 3 + 2; occupy(x.to, at * 3 + 2); }
                    weights[x.to] += z.weight;
                    origins[x.to] = if (x.step is Real && origins[x.to] == -1) at else -2;
                    filling[x.to] = z.weight;
                }
                if (x.a >= 0) { read(x.a, at, z.weight); }
                if (x.b >= 0) { read(x.b, at, z.weight); }
                if (readsThird(x.step)) { read(x.c, at, z.weight); }
                // Un nombre donné à une fonction s'écrit directement à sa place : il ne lui faut pas de registre.
                if (hasList(x.step)) { for (let v in r.lists[x.c]) { if (r.numbers[v] == null) { read(v, at, z.weight); } } }
                // Un calcul vérifié garde ses deux valeurs jusqu'au bout, pour le message. Sur x86-64, une addition sait se défaire.
                let isApart = at > 0 && (x.step is Multiply || cpu.byDivision.length == 0) && isSameWork(r.code[at - 1], x);
                if (isApart) { part(x.to, x.a); if (x.b >= 0) { part(x.to, x.b); } }
                else if (x.to >= 0 && x.a >= 0 && r.reals[x.to] == r.reals[x.a] && !(x.step is Load)) { befriend(x.to, x.a); }
                if (x.step is CallC && r.isWindows) {
                    if (x.to >= 0) { wishes[x.to] = 0; }
                    for (let k, v in r.lists[x.c]) { if (k < windows.length) { wishes[v] = if (r.reals[v]) k else windows[k]; } }
                }
                else if (x.step is Call or CallAt or CallC) {
                    if (x.to >= 0) { wishes[x.to] = 0; }
                    if (at >= r.coldAt && at + 1 < r.code.length && r.code[at + 1].step is Stop) { continue; }      // l'arrêt du programme : tout le reste passe avant
                    var wholes = 0; var reals = 0;
                    let all = r.lists[x.c];
                    for (let v in if (x.step is CallC) all.slice(0, all.length - x.scale) else all) {
                        if (r.reals[v]) { if (reals < 8) { wishes[v] = reals; } reals++; }
                        else { if (wholes < cpu.given.length) { wishes[v] = cpu.given[wholes]; } wholes++; }
                    }
                }
                if (x.step is Return && x.a >= 0) { wishes[x.a] = 0; }
                if (cpu.byDivision.length > 0 && x.to >= 0 && wishes[x.to] < 0) {       // là où le processeur laisse le résultat
                    if (x.step is Divide or DivideWhole) { wishes[x.to] = cpu.byDivision[0]; }
                    if (x.step is Modulo or ModuloWhole or MultiplyHigh or MultiplySigned) { wishes[x.to] = cpu.byDivision[1]; }
                }
            }
            forEach(z.before, v => { if (until[v] >= 0) { occupy(v, z.first * 3); } });
        }
        var wholes = 0; var reals = 0;
        for (let k, p in r.params) {
            if (until[p] >= 0) { occupy(p, 0); }        // lu dans la première zone seulement
            arrives.push(heads[p] >= 0 && starts[heads[p]] == 0 || isPinned[p]);        // sinon, son registre est peut-être à un autre
            if (k >= r.params.length - r.stacked) { continue; }
            if (r.isWindows && r.isFromC) { if (k < windows.length && wishes[p] < 0) { wishes[p] = if (r.reals[p]) k else windows[k]; } continue; }
            if (k == 0 && r.isAsked) { if (wishes[p] < 0) { wishes[p] = cpu.asked; } continue; }
            if (r.reals[p]) { if (reals < 8 && wishes[p] < 0) { wishes[p] = reals; } reals++; }
            else { if (wholes < cpu.given.length && wishes[p] < 0) { wishes[p] = cpu.given[wholes]; } wholes++; }
        }
    }

    private method part(a: int, b: int) {
        foes[a] ??= []; foes[a]!.push(b);
        foes[b] ??= []; foes[b]!.push(a);
    }
    private method befriend(a: int, b: int) {
        if (friends[a] < 0) { friends[a] = b; } else if (friends[a] != b) { others[a] = b; }
        if (friends[b] < 0) { friends[b] = a; } else if (friends[b] != a) { others[b] = a; }
    }

    private method forEach(bits: int[], action: (int) => void) {
        for (let w, all in bits) {
            var rest = all;
            while (rest != 0) {
                action(shared[w * 64 + rest.lowestBit()!]);
                rest ^= 1 << rest.lowestBit()!;
            }
        }
    }

    private method read(v: int, at: int, weight: int) {
        if (until[v] < 0) { until[v] = at * 3; }
        weights[v] += weight;
        deepest[v] = max(deepest[v], weight);
    }

    // La valeur de v est gardée de `start` au dernier moment connu.
    private method occupy(v: int, start: int) {
        let end = until[v];
        until[v] = -1;
        let head = heads[v];
        if (head >= 0 && starts[head] == end + 1) { starts[head] = start; return; }
        starts.push(start); ends.push(end); nexts.push(head);
        heads[v] = starts.length - 1;
    }

    // --- Le choix ---

    private var words: int = 0;
    private let busy: int[] = [];       // un bit par moment, pour chacun des registres

    private method choose() {
        words = r.code.length * 3 / 64 + 1;
        busy.pushAll([0; words * cpu.split * 2]);
        for (let i in 0..<r.code.length) {
            if (dead[i]) { continue; }
            let x = r.code[i];
            match (x.step) {
                Call, CallAt, CallC => {
                    if (i >= r.coldAt) { continue; }        // voir saveAround
                    for (let q in cpu.wholes) { if (!cpu.kept.contains(q)) { mark(q, i * 3 + 1); } }
                    for (let q in cpu.reals) { mark(cpu.split + q, i * 3 + 1); }
                }
                System => spoil(cpu.bySystem, i);
                Divide, Modulo, DivideWhole, ModuloWhole, MultiplyHigh, MultiplySigned => spoil(cpu.byDivision, i);
                ShiftLeft, ShiftRight, ShiftZero => { if (x.b >= 0) { spoil(cpu.byShift, i); } }
                MoveBytes, FillBytes => spoil(cpu.byCopy, i);
                else => {}
            }
        }
        let order: int[] = [];
        let ranks: double[] = [];
        var empty = NOWHERE;
        for (let v in 0..<heads.length) {
            var length = 0;
            var s = heads[v];
            while (s >= 0) { length += ends[s] - starts[s] + 1; s = nexts[s]; }
            ranks.push(-double(weights[v]) / (length + 12));
            if (isPinned[v]) {          // une place pour elle seule
                spills.pushAll([-1; words]);
                homes[v] = -1 - spillCount;
                spillCount++;
            } else if (heads[v] >= 0) { order.push(v); }
            else if (until[v] >= 0) {   // lue, mais jamais remplie, comme le nombre d'un « int? » qui vaut null : on y lit n'importe quoi, sans danger
                if (empty == NOWHERE) {
                    spills.pushAll([-1; words]);
                    empty = -1 - spillCount;
                    spillCount++;
                }
                homes[v] = empty;
            }
        }
        order.sortBy(v => ranks[v]);
        // Un nombre écrit dans le programme se lit très bien là où il est : il ne prend un registre que pour servir dans une boucle, s'il en reste un.
        let numbers = order.filter(v => origins[v] >= 0 && r.reals[v]);
        for (let v in order) { if (!(origins[v] >= 0 && r.reals[v])) { settle(v); } }
        for (let v in numbers) {
            let x = r.code[origins[v]];
            if (x.n == 0 || deepest[v] > filling[v]) { if (findRegister(v)) { continue; } }
            homes[v] = WRITTEN - written.length;
            written.push(x.n);
            dead[origins[v]] = true;
        }
        saveAround();
    }

    // Un appel à l'écart est rare : plutôt que d'interdire ses registres à tout le reste, il range ceux qui servent et les reprend ensuite.
    let around: int[][int] = [];        // pour ces appels, les registres à ranger ; cpu.split + q pour ceux des nombres à virgule
    var aroundCount: int = 0;
    private method saveAround() {
        for (let i in r.coldAt..<r.code.length) {
            let s = r.code[i].step;
            if (dead[i] || !(s is Call or CallAt or CallC)) { continue; }
            let at = i * 3 + 1;
            let all: int[] = [];
            for (let q in 0..<cpu.split * 2) { if (!(q < cpu.split && cpu.kept.contains(q)) && (busy[q * words + (at >> 6)] >> (at & 63) & 1) == 1) { all.push(q); } }
            if (all.length == 0) { continue; }
            around[i] = all;
            aroundCount = max(aroundCount, all.length);
        }
    }

    private method spoil(all: int[], i: int) { for (let q in all) { mark(q, i * 3 + 1); } }
    private method mark(q: int, at: int) { busy[q * words + (at >> 6)] |= 1 << (at & 63); }

    private method(bool) isFree(base: int, bits: int[], v: int) {
        var s = heads[v];
        while (s >= 0) {
            let from = starts[s]; let to = ends[s];
            let first = from >> 6; let last = to >> 6;
            if (first == last) {
                if ((bits[base + first] & mask(from & 63, to & 63)) != 0) { return false; }
            } else {
                if ((bits[base + first] & mask(from & 63, 63)) != 0 || (bits[base + last] & mask(0, to & 63)) != 0) { return false; }
                for (let w in first + 1..<last) { if (bits[base + w] != 0) { return false; } }
            }
            s = nexts[s];
        }
        return true;
    }

    private method fill(base: int, bits: int[], v: int) {
        var s = heads[v];
        while (s >= 0) {
            let from = starts[s]; let to = ends[s];
            let first = from >> 6; let last = to >> 6;
            if (first == last) { bits[base + first] |= mask(from & 63, to & 63); }
            else {
                bits[base + first] |= mask(from & 63, 63);
                bits[base + last] |= mask(0, to & 63);
                for (let w in first + 1..<last) { bits[base + w] = -1; }
            }
            s = nexts[s];
        }
    }

    private method(int) mask(from: int, to: int) { return -1 >>> (63 - to) & -1 << from; }

    private method(bool) findRegister(v: int) {
        let isReal = r.reals[v];
        let wish = wishes[v];
        if (wish >= 0 && take(v, wish, isReal)) { return true; }
        // Ce qui répond avant que la fonction n'ait fait de la place se passe de ceux qu'il faudrait d'abord ranger.
        let isEarly = heads[v] >= 0 && starts[heads[v]] < r.entry * 3;
        for (let friend in [friends[v], others[v]]) {
            if (friend >= 0 && homes[friend] >= 0 && !(foes[v] ?? []).any(f => homes[f] == homes[friend]) && !(isEarly && !isReal && cpu.kept.contains(homes[friend])) && take(v, homes[friend], isReal)) { return true; }
        }
        // Un ami qui n'a pas encore choisi aimerait peut-être un registre précis.
        if (friends[v] >= 0 && homes[friends[v]] == NOWHERE && wishes[friends[v]] >= 0 && take(v, wishes[friends[v]], isReal)) { return true; }
        let all = if (isReal) cpu.reals else cpu.wholes;
        if (let apart = foes[v]) {
            for (let i in 0..<all.length - (if (r.hasOwner) 1 else 0)) { if (!apart.any(f => homes[f] == all[i]) && take(v, all[i], false)) { return true; } }
        }
        for (let i in 0..<all.length - (if (r.hasOwner && !isReal) 1 else 0)) { if (take(v, all[i], isReal)) { return true; } }
        return false;
    }

    private method settle(v: int) {
        if (findRegister(v)) { return; }
        if (isWide[v]) {            // deux places qui se suivent, pour elle seule
            for (let _ in 1..2) { spills.pushAll([-1; words]); }
            homes[v] = -1 - spillCount;
            spillCount += 2;
            return;
        }
        // Plus de registre : une place en mémoire, que se partagent ceux qui ne servent pas en même temps.
        for (let n in 0..<min(spillCount, 40)) {
            if (isFree(n * words, spills, v)) { fill(n * words, spills, v); homes[v] = -1 - n; return; }
        }
        spills.pushAll([0; words]);
        fill(spillCount * words, spills, v);
        homes[v] = -1 - spillCount;
        spillCount++;
    }

    private method(bool) take(v: int, q: int, isReal: bool) {
        let base = (if (isReal) cpu.split + q else q) * words;
        if (!isFree(base, busy, v) || q == cpu.frame && !isReal && r.file != NONE) { return false; }      // --debug : voir m_select.gp
        fill(base, busy, v);
        homes[v] = q;
        if (!isReal) { used[q] = true; }
        return true;
    }
}
