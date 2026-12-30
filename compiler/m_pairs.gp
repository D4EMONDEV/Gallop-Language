// Fait avancer deux éléments à la fois une petite boucle qui parcourt des tableaux : un registre xmm contient deux nombres, et le processeur les
// calcule en une seule instruction.
//
//     for (let i in 0..<c.length) { c[i] = a[i] * 0.3 + b[i] * 0.7; }
//
// devient, en plus de la boucle de départ qui reste telle quelle :
//
//     tant qu'il reste quatre tours sans danger : les tours i et i + 1 ensemble, puis i + 2 et i + 3 ; i += 4
//     puis la boucle de départ, pour les derniers.
//
// Rien ne se voit dans le programme, qui donne exactement les mêmes nombres, au dernier chiffre près :
// - Les tours faits par deux sont ceux dont tous les indices sont bons : c'est la boucle de départ qui s'arrête à l'endroit d'une erreur.
// - Une somme de nombres à virgule dépend de l'ordre où on les ajoute : elle reste faite un par un. Une somme d'entiers, non.
// - Si un tour peut lire ce qu'un autre vient d'écrire, comme `t[i] = t[i - 1] + 1`, la boucle reste telle quelle. Quand cela dépend des tableaux
//   que reçoit la méthode, leurs adresses sont comparées avant de commencer.
// - Un calcul qui va trop loin arrête le programme, et regarder chacun ferait perdre tout ce que l'on gagne. Un premier passage, très court, regarde donc
//   si les nombres que lit la boucle sont assez petits pour que rien ne puisse dépasser. S'il y en a un grand, la boucle de départ s'en charge.
//
// Seules les boucles les plus simples sont ainsi changées : un seul chemin, sans `if` ni appel.
import m_ir;
import m_loops;

private let MOST_STEPS = 60;            // une boucle plus longue reste telle quelle
private let MOST_IN_TWO = 16;           // et au-delà de tant de calculs, deux tours à la fois suffisent, au lieu de quatre
private let MOST_CHECKS = 6;            // les adresses que l'on compare avant de commencer
private let CALM = [52, 36];            // des nombres « assez petits » : moins de 2 puissance 52, ou 36 si cela ne suffit pas
private let CALM_TOTAL = [36, 30];      // de même quand la boucle fait une somme
private let LEAST_TURNS = 16;           // en dessous, regarder d'abord tous les nombres ne vaut pas la peine
private let SAFE = 4611686018427387904.0;       // 2 puissance 62 : ce qui reste en dessous tient toujours dans un int
private let FAR = 1e300;                // peut valoir n'importe quoi

// Ce que contient un registre de la boucle, vu depuis le début d'un groupe de tours.
private enum Lane {
    Still(r: int),                      // la même chose à chaque tour, dans ce registre rempli avant la boucle
    Turn(plus: int),                    // le numéro du tour, plus un nombre
    TurnReal(plus: int),                // de même, en nombre à virgule
    Place(at: Spot),                    // l'adresse de l'élément i d'un tableau, plus `offset`
    Two(all: int[]),                    // un nombre par tour : un registre pour chaque groupe de deux
}

// Une lecture ou une écriture de l'élément i.
private struct Reach { x: Ins; isWriting: bool; }

class Pairer {
    let r: Routine;
    let isReader: bool[];
    private var reads: int[] = [];              // combien d'instructions de la fonction lisent chaque registre
    private let sources: int[][] = [];          // les blocs qui sautent à chaque étiquette

    private var body: Ins[] = [];               // la boucle, sans son étiquette ni son dernier saut
    private var i: int = NONE;                  // son compteur
    private var end: Ins = Ins { step: Step.Nothing };  // son dernier saut
    private var top: int = NONE;                // son étiquette
    private var before: int = NONE;             // celle que l'on place juste avant : la boucle de départ, si l'on ne peut pas aller par deux
    private var count: int = 0;                 // le nombre de groupes de deux tours
    private var gate: Ins[] = [];               // ce qui se fait avant la boucle : d'abord les vérifications,
    private var ready: Ins[] = [];              // puis ce dont elle se sert
    private var first: Ins[] = [];              // au début de chaque tour de la nouvelle boucle
    private var groups: Ins[][] = [];
    private var last: Ins[] = [];               // à la fin de chaque tour
    private var tail: Ins[] = [];               // après elle
    private var lanes: Lane[int] = [];
    private var shift: int = 0;                 // de combien le compteur a déjà avancé dans ce tour
    private var limit: int = NONE;              // le premier tour que l'on ne peut pas faire par deux
    private var latest: int = NONE;             // le dernier où peut donc commencer un tour de la nouvelle boucle ; NONE : pas encore calculé
    private var least: int = 0;                 // le plus petit nombre ajouté au compteur pour lire un tableau
    private var twins: int[int] = [];           // deux fois ce registre
    private var steps: int[int] = [];           // les compteurs des deux premiers tours, plus ce nombre
    private var turnReal: int = NONE;           // le compteur, en nombre à virgule
    private var reaches: Reach[] = [];
    private var isUseful: bool = false;
    // Les calculs qui s'arrêtent s'ils vont trop loin.
    private var isSure: bool = false;           // la boucle en contient
    private var calm: int = 0;                  // un nombre lu ou reçu reste entre -(1 << calm) et 1 << calm
    private var sizes: double[int] = [];        // le plus grand nombre, sans son signe, que peut contenir ce registre
    private var isSeen: bool[int] = [];         // ceux que l'on a déjà vérifiés avant la boucle
    private var isShort: bool = false;          // le numéro du tour reste petit, lui aussi
    private var sums: bool[int] = [];           // les sommes à vérifier
    private var isTooWide: bool = false;        // des nombres plus petits auraient suffi
    private var loaded: bool[int] = [];         // les nombres entiers lus dans des tableaux
    private var began: int = NONE;              // le premier tour, s'il peut falloir tout refaire
    private var redo: int = NONE;

    method run() {
        let plan = Plan { r: r, isReader: isReader };
        plan.prepare();
        if (!plan.hasLoop) { return; }
        var hasChanged = false;
        for (let h in 1..<plan.blocks.length) {
            let b = plan.blocks[h];
            if (!plan.blocks[h - 1].isGate || b.isCold || b.isWild || b.code.length < 4 || b.code.length > MOST_STEPS) { continue; }
            let back = b.code.last();
            if (!(b.code[0].step is Label) || !(back.step is Branch) || back.c != b.code[0].n || !(back.test is Less or LessEqual or NotEqual) || back.a < 0) { continue; }
            if (b.code.any(x => !isKnown(x.step)) || plan.bodyOf(h).length != 1) { continue; }
            if (reads.length == 0) { reads = countReads(r); findSources(plan); }
            isSure = b.code.any(x => x.step is Branch && isOver(x.test));
            let hasTotal = b.code.any(x => x.step is Add or Subtract && x.to >= 0 && x.to != back.a && (x.a == x.to || x.b == x.to));
            var isReady = false;
            for (let k in if (hasTotal) CALM_TOTAL.copy() else CALM.copy()) {
                calm = k;
                isTooWide = false;
                isReady = prepare(b, h, plan);
                if (isReady || !isTooWide) { break; }
            }
            if (!isReady) { continue; }
            plan.blocks[h - 1].code.pushAll(whole());
            // Ce qui suit la boucle.
            b.code.push(Ins { step: Step.Label, n: after });
            hasChanged = true;
        }
        if (hasChanged) { plan.write(); }
    }
    private var after: int = NONE;

    private method(bool) isKnown(s: Step) {
        return match (s) {
            Label, Nothing, Number, Copy, Address, Load, Store, StoreNumber, AddNumber, Branch, ToReal => true;
            Multiply, MultiplyHigh, MultiplySigned, ShiftRight, LowestBit, HighestBit, ToWhole, Resize, BitsToReal, RealToBits, SetIf, SetIfReal => true;    // si rien n'y change
            else => isCalculation(s) || isDivision(s);
        };
    }

    // Prépare la nouvelle boucle ; false si celle-ci doit rester telle quelle.
    private method(bool) prepare(b: CodeBlock, h: int, plan: Plan) {
        end = b.code.last();
        i = end.a;
        top = end.c;
        body = b.code.slice(1, b.code.length - 1).filter(x => !(x.step is Nothing or Label));       // une étiquette au milieu ne sert à personne
        let given: int[int] = [];
        for (let x in body) { if (x.to >= 0) { given[x.to] = (given[x.to] ?? 0) + 1; } }
        if (given[i] != 1 || end.b >= 0 && given.contains(end.b)) { return false; }
        if (end.b < 0 && end.n < 8) { return false; }                  // trop peu de tours
        for (let n in given.values()) { if (n != 1) { return false; } }
        if (!body.any(x => x.step is Store or StoreNumber or AddNumber || x.to >= 0 && x.to != i && (x.a == x.to || x.b == x.to))) { return false; }
        // Ce que la boucle calcule ne sert pas après elle : la nouvelle ne le range pas.
        let inside: int[int] = [];
        let note = (x: Ins) => { eachRead(r, x, v => { inside[v] = (inside[v] ?? 0) + 1; }); };
        for (let x in body + [end]) { note(x); }
        for (let e in ownEndings(h, plan)) { for (let x in plan.blocks[e].code) { note(x); } }
        for (let v in given.keys()) {
            if (v != i && !isTotal(v) && reads[v] != (inside[v] ?? 0)) { return false; }
        }
        count = if (body.filter(x => !(x.step is Branch && isOver(x.test))).length > MOST_IN_TWO) 1 else 2;
        gate = []; ready = []; first = []; groups = []; last = []; tail = [];
        for (let _ in 0..<count) { groups.push([]); }
        lanes = []; twins = []; steps = []; reaches = [];
        sizes = []; isSeen = []; isShort = false; sums = []; loaded = []; began = NONE;
        shift = 0; least = 0; turnReal = NONE; latest = NONE; isUseful = false;
        let depth = max(r.depths[top] - 1, 0);
        before = label(depth);
        after = label(depth);
        redo = label(depth);
        limit = fresh(false);
        gate.push(Ins { step: Step.Branch, test: Test.Less, a: i, n: 0, c: before });
        let more = if (end.test is LessEqual) 1 else 0;
        if (end.b >= 0) {
            gate.push(Ins { step: Step.Add, to: limit, a: end.b, n: more });
            gate.push(Ins { step: Step.Branch, test: Test.LessEqual, a: limit, n: 0, c: before });      // `limit - 4` ne doit pas déborder
        } else { gate.push(Ins { step: Step.Number, to: limit, n: end.n + more }); }
        for (let x in body) { if (!follow(x, plan, given)) { return false; } }
        if (!isUseful || !areApart()) { return false; }
        if (least < 0) { gate.push(Ins { step: Step.Branch, test: Test.Less, a: i, n: -least, c: before }); }
        verify();
        return !isSure || lookFirst();
    }

    private method findSources(plan: Plan) {
        for (let _ in r.depths) { sources.push([]); }
        for (let k, b in plan.blocks) {
            for (let x in b.code) { if (x.step is Jump) { sources[x.n].push(k); } else if (isBranch(x.step)) { sources[x.c].push(k); } }
        }
    }
    // Les arrêts du programme auxquels seule mène cette boucle, comme « l'indice 12 n'existe pas » : ce qu'ils lisent ne sert à rien d'autre.
    private method(int[]) ownEndings(h: int, plan: Plan) {
        let found: int[] = [];
        for (let x in body) {
            if (!isBranch(x.step) || !plan.isEnding[x.c]) { continue; }
            let all = plan.endingFrom(x.c);
            let isOwn = all.all(e => plan.blocks[e].code[0].step is Label && sources[plan.blocks[e].code[0].n].all(s => s == h || all.contains(s)));
            if (isOwn) { for (let e in all) { if (!found.contains(e)) { found.push(e); } } }
        }
        return found;
    }

    // La nouvelle boucle, avec ce qui l'entoure.
    private method(Ins[]) whole() {
        let again = label(r.depths[top]);
        let all = gate + ready;
        all.push(Ins { step: Step.Label, n: again });
        all.pushAll(first);
        for (let g in groups) { all.pushAll(g); }
        all.pushAll(last);
        all.push(Ins { step: Step.Add, to: i, a: i, n: count * 2 });
        all.push(Ins { step: Step.Branch, test: Test.LessEqual, a: i, b: latest, c: again });
        all.pushAll(tail);
        all.push(Ins { step: Step.Branch, test: if (end.test is LessEqual) Test.Greater else Test.GreaterEqual, a: i, b: end.b, n: end.n, c: after });
        if (began != NONE) {
            all.push(Ins { step: Step.Jump, n: before });
            all.push(Ins { step: Step.Label, n: redo });
            all.push(Ins { step: Step.Copy, to: i, a: began });
        }
        all.push(Ins { step: Step.Label, n: before });
        return all;
    }

    private method(int) label(depth: int) { r.depths.push(depth); return r.depths.length - 1; }
    private method(int) fresh(isReal: bool) { return r.register(isReal); }
    private method(int) numberIn(out: Ins[], n: int) {
        let to = fresh(false);
        r.numbers[to] = n;
        out.push(Ins { step: Step.Number, to: to, n: n });
        return to;
    }

    // Reste-t-il assez de tours ? Sinon, la boucle de départ s'en charge.
    private method verify() {
        if (latest != NONE) { return; }
        latest = fresh(false);
        gate.push(Ins { step: Step.Subtract, to: latest, a: limit, n: count * 2 });
        gate.push(Ins { step: Step.Branch, test: Test.Greater, a: i, b: latest, c: before });
    }

    // --- Les calculs qui ne doivent pas aller trop loin ---

    // Le premier passage : tous les nombres que lira la boucle sont-ils petits ? Ajouter 1 << calm à un tel nombre donne un nombre sans signe qui n'a que
    // calm + 1 bits : il suffit de réunir les bits de tous. false si la boucle change elle-même des nombres qu'elle lira plus tard.
    // Une boucle qui n'écrit nulle part les regarde plutôt en même temps qu'elle calcule : si l'un d'eux est trop grand, tout est à refaire, un par un.
    private method(bool) lookFirst() {
        let places: Ins[] = [];
        for (let k, o in reaches) {
            if (o.isWriting || r.reals[o.x.to]) { continue; }
            var isOwn = false;          // la boucle vient de l'écrire : voir sizeRead
            for (let j, w in reaches) {
                if (!w.isWriting) { continue; }
                if (w.x.a == o.x.a && w.x.n == o.x.n) { if (j < k) { isOwn = true; } continue; }
                if (!isSameTurn(w.x, o.x) && (w.x.a == o.x.a || touches(w.x, o.x))) { return false; }
            }
            if (!isOwn && !places.any(p => p.a == o.x.a && p.n == o.x.n)) { places.push(o.x); }
        }
        if (places.length == 0) { return true; }
        let turns = fresh(false);
        gate.push(Ins { step: Step.Subtract, to: turns, a: latest, b: i });
        gate.push(Ins { step: Step.Branch, test: Test.Less, a: turns, n: LEAST_TURNS - count * 2, c: before });
        let start = numberIn(gate, 1 << calm);
        let more = fresh(true); let none = numberIn(gate, 0);
        gate.push(Ins { step: Step.Pair, to: more, a: start, b: start });
        let all = (1..2).map(_ => fresh(true));
        for (let v in all) { gate.push(Ins { step: Step.Pair, to: v, a: none, b: none }); }
        let turn = fresh(false);
        gate.push(Ins { step: Step.Copy, to: turn, a: i });
        let look = (out: Ins[], g: int, two: int) => {
            let moved = fresh(true);
            out.push(Ins { step: Step.PairAdd, to: moved, a: two, b: more });
            out.push(Ins { step: Step.PairOr, to: all[g], a: all[g], b: moved });
        };
        if (!reaches.any(o => o.isWriting)) {
            for (let g, out in groups) {
                let reads = out.filter(x => x.step is Load && loaded.contains(x.to));
                for (let x in reads) { look(out, g, x.to); }
            }
            began = turn;
            let rest = tail;
            tail = [];
            decide(tail, all, redo);
            tail.pushAll(rest);
            return true;
        }
        let again = label(r.depths[top]);
        gate.push(Ins { step: Step.Label, n: again });
        for (let p in places) {
            for (let g in 0..<count) {
                let two = fresh(true);
                gate.push(Ins { step: Step.Load, to: two, a: p.a, b: turn, scale: 8, n: p.n + g * 16, size: 16, about: p.about });
                look(gate, g, two);
            }
        }
        gate.push(Ins { step: Step.Add, to: turn, a: turn, n: count * 2 });
        gate.push(Ins { step: Step.Branch, test: Test.LessEqual, a: turn, b: latest, c: again });
        decide(gate, all, before);
        return true;
    }
    // Deux tableaux lus à la même place : si c'est le même, un tour n'y voit jamais ce qu'un autre a écrit.
    private method(bool) isSameTurn(w: Ins, o: Ins) { return w.about is Item or Link && o.about is Item or Link && w.n == o.n; }
    // Jusqu'où peut aller le nombre que l'on vient de lire : ce que le premier passage a vu, ou ce que ce tour a peut-être écrit là entre-temps.
    private method(double) sizeRead(o: Ins) {
        var most = double(1 << calm);
        for (let w in reaches) {
            if (!w.isWriting || !(w.x.a == o.a && w.x.n == o.n) && !isSameTurn(w.x, o)) { continue; }
            most = max(most, match (w.x.step) { Store => sizeOf(w.x.c); StoreNumber => abs(double(w.x.c)); else => FAR; });
        }
        return most;
    }
    // Un seul nombre trop grand, et le programme va là-bas.
    private method decide(out: Ins[], all: int[], far: int) {
        out.push(Ins { step: Step.PairOr, to: all[0], a: all[0], b: all[1] });
        let halves = (0..1).map(_ => fresh(false));
        for (let k, h in halves) { out.push(Ins { step: Step.Half, to: h, a: all[0], n: k }); }
        let bits = fresh(false); let high = fresh(false);
        out.push(Ins { step: Step.Or, to: bits, a: halves[0], b: halves[1] });
        out.push(Ins { step: Step.ShiftZero, to: high, a: bits, n: calm + 1 });
        out.push(Ins { step: Step.Branch, test: Test.NotEqual, a: high, n: 0, c: far });
    }

    // Ce registre reste-t-il tout le long sous cette limite ? Ce que l'on ne sait pas d'avance se vérifie avant la boucle.
    private method(double) sizeOf(v: int) {
        match (laneOf(v)) {
            Turn, TurnReal => {
                if (!isShort) {
                    isShort = true;
                    gate.push(Ins { step: Step.Branch, test: Test.Greater, a: limit, b: numberIn(gate, 1 << 40), c: before });
                }
                return 2199023255552.0;     // 2 puissance 41
            }
            Still(s) => {
                if (let n = r.numbers[s]) { return abs(double(n)); }
                if (r.reals[s]) { return FAR; }
                if (!isSeen.contains(s)) { isSeen[s] = true; askSmall(s, calm); }
                return double(1 << calm);
            }
            Two => return sizes[v] ?? FAR;
            Place => return FAR;
        }
    }
    // Ce registre est-il entre -(1 << bits) et 1 << bits ? Sinon, la boucle de départ se charge de tout.
    private method askSmall(s: int, bits: int) {
        let moved = fresh(false); let high = fresh(false);
        gate.push(Ins { step: Step.Add, to: moved, a: s, b: numberIn(gate, 1 << bits) });
        gate.push(Ins { step: Step.ShiftZero, to: high, a: moved, n: bits + 1 });
        gate.push(Ins { step: Step.Branch, test: Test.NotEqual, a: high, n: 0, c: before });
    }
    // Jusqu'où peut aller le résultat de ce calcul.
    private method(double) sizeAfter(step: Step, a: int, b: int, n: int) {
        let p = sizeOf(a); let q = if (b >= 0) sizeOf(b) else abs(double(n));
        let mixed = () => { var m = 2.0; while (m <= max(p, q) && m < SAFE) { m *= 2.0; } return if (m < SAFE) m * 2.0 else FAR; };
        return match (step) {
            Add, Subtract => p + q;
            Multiply => p * q;
            Negate => p;
            Invert => p + 1.0;
            And => if (b < 0 && n >= 0) double(n) else mixed();
            Or, Xor => mixed();
            ShiftLeft => p * double(1 << min(n & 63, 62)) * 2.0;
            ShiftZero => if ((n & 63) < 3) FAR else double(1 << 64 - (n & 63));
            else => FAR;
        };
    }
    // `if ce calcul va trop loin, le programme s'arrête` : cela n'arrivera pas.
    private method(bool) followSure(x: Ins, given: int[int]) {
        for (let v in [x.a, x.b]) {
            if (v >= 0 && v != i && given.contains(v) && !lanes.contains(v)) { sums[v] = true; return isTotal(v); }        // voir followTotal
        }
        if (sizeAfter(stepOf(x.test), x.a, x.b, x.n) < SAFE) { return true; }
        isTooWide = true;
        return false;
    }

    // --- Ce que contient chaque registre ---

    private method(Lane) laneOf(v: int) {
        if (v == i) { return Lane.Turn(shift); }
        return lanes[v] ?? Lane.Still(v);
    }
    private method(bool) isNextTurn(v: int) { return match (laneOf(v)) { Turn(plus) => plus == 1; else => false; }; }
    private method(int?) stillOf(v: int) { return if (v < 0) v else match (laneOf(v)) { Still(s) => s; else => null; }; }

    // Les nombres de ce registre pour les deux tours de ce groupe ; NONE si l'on ne sait pas les réunir.
    private method(int) twoOf(v: int, group: int) {
        match (laneOf(v)) {
            Two(all) => return all[group];
            Still(s) => return twinOf(s);
            Turn(plus) => {
                if (steps.length == 0) { startSteps(); }
                if (let known = steps[plus + group * 2]) { return known; }
                let to = fresh(true);
                first.push(Ins { step: Step.PairAdd, to: to, a: steps[0]!, b: twinOf(numberIn(ready, plus + group * 2)) });
                steps[plus + group * 2] = to;
                return to;
            }
            TurnReal(plus) => {
                if (turnReal == NONE) {
                    let one = fresh(true);
                    first.push(Ins { step: Step.ToReal, to: one, a: i });
                    turnReal = fresh(true);
                    first.push(Ins { step: Step.Pair, to: turnReal, a: one, b: one });
                }
                let more = fresh(true);
                ready.push(Ins { step: Step.Pair, to: more, a: realIn(plus + group * 2), b: realIn(plus + group * 2 + 1) });
                let to = fresh(true);
                groups[group].push(Ins { step: Step.RealAdd, to: to, a: turnReal, b: more, size: 16 });
                return to;
            }
            Place => return NONE;
        }
    }
    private method(int) realIn(n: int) {
        let to = fresh(true);
        let bits: int[] = [];
        bits.pushLittleDouble(double(n), 8);
        ready.push(Ins { step: Step.Real, to: to, n: bits.littleIntAt(0, 8) });
        return to;
    }
    // i et i + 1, qui avancent avec la boucle.
    private method startSteps() {
        let next = fresh(false);
        ready.push(Ins { step: Step.Add, to: next, a: i, n: 1 });
        let to = fresh(true);
        ready.push(Ins { step: Step.Pair, to: to, a: i, b: next });
        last.push(Ins { step: Step.PairAdd, to: to, a: to, b: twinOf(numberIn(ready, count * 2)) });
        steps[0] = to;
    }
    private method(int) twinOf(s: int) {
        let n = r.numbers[s];
        if (let known = twins[s]) { return known; }
        if (n != null) { for (let other, to in twins) { if (r.numbers[other] == n) { return to; } } }
        let to = fresh(true);
        ready.push(Ins { step: Step.Pair, to: to, a: s, b: s });
        twins[s] = to;
        return to;
    }

    // --- Chaque instruction ---

    private method(bool) follow(x: Ins, plan: Plan, given: int[int]) {
        if (x.step is Branch) { return followCheck(x, plan, given); }
        if (x.to == i) {
            // `i = i + 1`, ou la copie d'un registre qui le contient déjà, comme dans `b[i] = a[i + 1]`.
            let isNext = if (x.step is Copy) isNextTurn(x.a) else x.step is Add && x.a == i && x.b < 0 && x.n == 1;
            if (shift != 0 || !isNext) { return false; }
            shift = 1;
            return true;
        }
        // Lu avant d'être rempli : la valeur vient du tour d'avant.
        var isEarly = false;
        eachRead(r, x, v => { if (v != i && given.contains(v) && !lanes.contains(v)) { isEarly = true; } });
        if (isEarly) { return followTotal(x); }
        let a = stillOf(x.a);
        let b = stillOf(x.b);
        match (x.step) {
            Number, Real => { keepStill(x, x); return true; }
            Load => {
                if (a != null && b != null) {
                    if (x.about is Fresh || body.any(w => w.step is Store or StoreNumber or AddNumber && touches(w, x))) { return false; }
                    verify();
                    keepStill(x, x with { a: a, b: b });
                    return true;
                }
                let at = placeOf(x) ?? return false;
                if (x.size != 8) { return false; }
                reach(x, at, false);
                spread(x.to, group => Ins { step: Step.Load, a: at.base, b: i, scale: 8, n: at.offset + group * 16, size: 16, about: x.about });
                if (!r.reals[x.to]) {
                    if (isSure) { sizes[x.to] = sizeRead(reaches.last().x); }
                    if (laneOf(x.to) is Two(all)) { for (let v in all) { loaded[v] = true; } }
                }
                return true;
            }
            Store, StoreNumber, AddNumber => return followWrite(x);
            Copy => {
                lanes[x.to] = laneOf(x.a);
                if (let size = sizes[x.a]) { sizes[x.to] = size; }
                return true;
            }
            Address => {
                if (a != null && b != null) { keepStill(x, x with { a: a, b: b }); return true; }
                lanes[x.to] = Lane.Place(placeOf(x) ?? return false);
                return true;
            }
            else => {}
        }
        if (a != null && b != null) {
            if (isDivision(x.step)) { verify(); }
            keepStill(x, x with { a: a, b: b });
            return true;
        }
        if (x.step is Add or Subtract && x.b < 0) {
            if (laneOf(x.a) is Turn(plus) && x.n > -1_000_000 && x.n < 1_000_000) { lanes[x.to] = Lane.Turn(if (x.step is Add) plus + x.n else plus - x.n); return true; }
        }
        if (x.step is ToReal) {
            if (x.size != 8) { return false; }
            if (laneOf(x.a) is Turn(plus)) { lanes[x.to] = Lane.TurnReal(plus); return true; }
            return false;
        }
        return calculate(x);
    }

    // La même chose à chaque tour : calculé une fois, avant la boucle.
    private method keepStill(x: Ins, copy: Ins) {
        let to = fresh(r.reals[x.to]);
        r.numbers[to] = r.numbers[x.to];
        gate.push(copy with { to: to });
        lanes[x.to] = Lane.Still(to);
    }

    private method spread(to: int, make: (int) => Ins) {
        let all: int[] = [];
        for (let g in 0..<count) {
            let two = fresh(true);
            groups[g].push(make(g) with { to: two });
            all.push(two);
        }
        lanes[to] = Lane.Two(all);
    }

    // L'élément i d'un tableau : où il est, sans compter i.
    private method(Spot?) placeOf(x: Ins) {
        if (x.a >= 0 && x.b < 0 && laneOf(x.a) is Place(at)) { return at.plus(x.n); }
        let base = stillOf(x.a) ?? return null;
        if (x.b < 0 || x.scale != 8) { return null; }
        return if (laneOf(x.b) is Turn(plus)) Spot { base: base, offset: x.n + plus * 8 } else null;
    }

    private method reach(x: Ins, at: Spot, isWriting: bool) {
        reaches.push(Reach { x: x with { a: at.base, b: NONE, n: at.offset }, isWriting: isWriting });       // `to` : le registre que remplit une lecture
    }

    private method(bool) followWrite(x: Ins) {
        let at = placeOf(x) ?? return false;
        if (x.size != 8) { return false; }
        reach(x, at, true);
        isUseful = true;
        for (let g in 0..<count) {
            let place = Ins { step: Step.Store, a: at.base, b: i, scale: 8, n: at.offset + g * 16, size: 16, about: x.about };
            var value = NONE;
            if (x.step is Store) { value = twoOf(x.c, g); if (value == NONE) { return false; } }
            else if (x.step is StoreNumber) { value = twinOf(numberIn(ready, x.c)); }
            else {
                let old = fresh(true);
                groups[g].push(place with { step: Step.Load, to: old });
                value = fresh(true);
                groups[g].push(Ins { step: Step.PairAdd, to: value, a: old, b: twinOf(numberIn(ready, x.c)) });
            }
            groups[g].push(place with { c: value });
        }
        return true;
    }

    // Un indice vérifié à chaque tour borne le nombre de tours. Ce qui ne dépend pas du tour se vérifie une fois.
    private method(bool) followCheck(x: Ins, plan: Plan, given: int[int]) {
        if (!plan.isEnding[x.c]) { return false; }
        let isEarly = [x.a, x.b].any(v => v >= 0 && v != i && given.contains(v) && !lanes.contains(v));
        let a = stillOf(x.a);
        let b = stillOf(x.b);
        if (isOver(x.test) && (isEarly || a == null || b == null)) { return followSure(x, given); }
        if (a != null && b != null) { gate.push(x with { a: a, b: b, c: before }); return true; }
        if (x.test is BelowEqual && a != null && x.b >= 0) { return bound(x.b, a, 0); }
        return x.test is AboveEqual && b != null && bound(x.a, b, x.n);
    }
    // Le tour v doit rester plus petit que ce registre, ou que ce nombre.
    private method(bool) bound(v: int, b: int, n: int) {
        if (laneOf(v) is Turn(plus)) {
            least = min(least, plus);
            if (plus == 0 && !(end.test is LessEqual) && b == end.b && (b >= 0 || n == end.n)) { return true; }
            var bound = b;
            if (b < 0) { bound = numberIn(gate, n - plus); }
            else if (plus != 0) { bound = fresh(false); gate.push(Ins { step: Step.Subtract, to: bound, a: b, n: plus }); }
            latest = NONE;
            let skip = label(max(r.depths[top] - 1, 0));
            gate.push(Ins { step: Step.Branch, test: Test.LessEqual, a: limit, b: bound, c: skip });
            gate.push(Ins { step: Step.Copy, to: limit, a: bound });
            gate.push(Ins { step: Step.Label, n: skip });
            return true;
        }
        return false;
    }

    // --- Les calculs ---

    private method(bool) calculate(x: Ins) {
        let isReal = x.step is RealAdd or RealSubtract or RealMultiply or RealDivide or RealNegate or RealAbsolute or SquareRoot;
        if (isReal && x.size != 8) { return false; }
        if (!isReal && !isPaired(x)) { return false; }
        if (!isReal && isSure) { sizes[x.to] = sizeAfter(x.step, x.a, x.b, x.n); }
        let firsts: int[] = []; let seconds: int[] = [];
        for (let g in 0..<count) {
            firsts.push(twoOf(x.a, g));
            seconds.push(if (x.b >= 0) twoOf(x.b, g) else NONE);
            if (firsts[g] == NONE || x.b >= 0 && seconds[g] == NONE) { return false; }
        }
        if (isReal) { spread(x.to, g => x with { a: firsts[g], b: seconds[g], size: 16 }); return true; }
        match (x.step) {
            ShiftLeft, ShiftZero => {
                let step = if (x.step is ShiftLeft) Step.PairLeft else Step.PairRight;
                spread(x.to, g => Ins { step: step, a: firsts[g], n: x.n & 63 });
            }
            Multiply => multiply(x, firsts);
            Negate => { let zero = twinOf(numberIn(ready, 0)); spread(x.to, g => Ins { step: Step.PairSubtract, a: zero, b: firsts[g] }); }
            Invert => { let all = twinOf(numberIn(ready, -1)); spread(x.to, g => Ins { step: Step.PairXor, a: firsts[g], b: all }); }
            else => {
                let number = if (x.b < 0) twinOf(numberIn(ready, x.n)) else NONE;
                spread(x.to, g => Ins { step: pairedStep(x.step), a: firsts[g], b: if (x.b < 0) number else seconds[g] });
            }
        }
        return true;
    }

    private method(bool) isPaired(x: Ins) {
        return match (x.step) {
            Add, Subtract, And, Or, Xor, Negate, Invert => true;
            ShiftLeft, ShiftZero => x.b < 0;
            Multiply => x.b < 0 && x.n > 0 && (x.n & (x.n - 1) & ((x.n & (x.n - 1)) - 1)) == 0;    // un ou deux bits
            else => false;
        };
    }
    private method(Step) pairedStep(s: Step) {
        return match (s) { Add => Step.PairAdd; Subtract => Step.PairSubtract; And => Step.PairAnd; Or => Step.PairOr; else => Step.PairXor; };
    }

    // Par 8, un décalage ; par 10, la somme de deux.
    private method multiply(x: Ins, firsts: int[]) {
        let low = x.n.lowestBit()!;
        let high = (x.n & (x.n - 1)).lowestBit();
        if (high == null) { spread(x.to, g => Ins { step: Step.PairLeft, a: firsts[g], n: low }); return; }
        let lows: int[] = []; let highs: int[] = [];
        for (let g in 0..<count) {
            lows.push(if (low == 0) firsts[g] else fresh(true));
            if (low > 0) { groups[g].push(Ins { step: Step.PairLeft, to: lows[g], a: firsts[g], n: low }); }
            highs.push(fresh(true));
            groups[g].push(Ins { step: Step.PairLeft, to: highs[g], a: firsts[g], n: high });
        }
        spread(x.to, g => Ins { step: Step.PairAdd, a: lows[g], b: highs[g] });
    }

    // --- Les sommes ---

    // `total += x` : ce registre n'est lu que là où il change.
    private method(bool) isTotal(v: int) {
        return body.any(x => x.to == v && !r.reals[v] && x.step is Add or Subtract or And or Or or Xor && (x.a == v) != (x.b == v))
            && body.filter(x => (x.a == v || x.b == v || readsThirdOf(x) == v) && !(x.step is Branch && isOver(x.test))).length == 1 && end.a != v && end.b != v;
    }
    private method(int) readsThirdOf(x: Ins) { return if (x.step is Store) x.c else NONE; }

    private method(bool) followTotal(x: Ins) {
        if (x.to < 0 || !isTotal(x.to) || x.step is Subtract && x.b == x.to) { return false; }
        let by = if (x.a == x.to) x.b else x.a;
        // Ajouter le même nombre à chaque tour, ou une valeur qui vient elle-même du tour d'avant.
        if (by < 0 && x.a != x.to) { return false; }
        if (by >= 0 && by != i && !lanes.contains(by) && body.any(y => y.to == by)) { return false; }
        if (sums.contains(x.to)) {
            // Même si tous les nombres étaient les plus grands possible, cette somme ne sortirait pas des int.
            let size = if (by >= 0) sizeOf(by) else abs(double(x.n));
            let most = SAFE / max(size, 1.0);
            if (most < 1000000.0) { isTooWide = true; return false; }
            if (most < 1e12) { gate.push(Ins { step: Step.Branch, test: Test.Greater, a: limit, b: numberIn(gate, int(most)), c: before }); }
            else if (!isShort) { isShort = true; gate.push(Ins { step: Step.Branch, test: Test.Greater, a: limit, b: numberIn(gate, 1 << 40), c: before }); }
            askSmall(x.to, 61);
        }
        let step = if (x.step is Subtract) Step.PairAdd else pairedStep(x.step);
        let start = numberIn(ready, if (x.step is And) -1 else 0);
        let sums: int[] = [];
        for (let g in 0..<count) {
            let value = if (by >= 0) twoOf(by, g) else twinOf(numberIn(ready, x.n));
            if (value == NONE) { return false; }
            let sum = fresh(true);
            ready.push(Ins { step: Step.Pair, to: sum, a: start, b: start });
            groups[g].push(Ins { step: step, to: sum, a: sum, b: value });
            sums.push(sum);
        }
        if (count == 2) { tail.push(Ins { step: step, to: sums[0], a: sums[0], b: sums[1] }); }
        for (let half in 0..1) {
            let one = fresh(false);
            tail.push(Ins { step: Step.Half, to: one, a: sums[0], n: half });
            tail.push(Ins { step: x.step, to: x.to, a: x.to, b: one });
        }
        isUseful = true;
        return true;
    }

    // --- Les adresses ---

    // Un tour ne lit ni ne change jamais ce que change l'autre tour du même groupe ? Ce que l'on ne sait pas d'avance se vérifie avant la boucle.
    private method(bool) areApart() {
        var checks = 0;
        for (let k, w in reaches) {
            if (!w.isWriting) { continue; }
            for (let j, o in reaches) {
                if (j == k || o.isWriting && j < k) { continue; }
                if (w.x.a == o.x.a) { if (w.x.n != o.x.n && abs(w.x.n - o.x.n) < 16) { return false; } continue; }
                let isSame = w.x.about is Item or Link && o.x.about is Item or Link && w.x.n == o.x.n;      // le même tableau, ou deux tableaux séparés
                if (isSame || !touches(w.x, o.x)) { continue; }
                checks++;
                if (checks > MOST_CHECKS) { return false; }
                let apart = fresh(false);
                gate.push(Ins { step: Step.Subtract, to: apart, a: addressOf(w.x.a), b: addressOf(o.x.a) });
                let far = fresh(false);
                gate.push(Ins { step: Step.Add, to: far, a: apart, n: w.x.n - o.x.n + 15 });
                gate.push(Ins { step: Step.Branch, test: Test.BelowEqual, a: far, n: 30, c: before });
            }
        }
        return true;
    }
    private method(int) addressOf(base: int) {
        if (base >= 0) { return base; }
        let to = fresh(false);
        gate.push(Ins { step: Step.Address, to: to, a: base });
        return to;
    }
}
