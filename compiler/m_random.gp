// Éprouve l'étage du bas du générateur de code machine : compiler/m_registers.gp, m_select.gp, m_x64.gp et m_elf.gp.
//
//     gallop run compiler/m_random.gp [nombre de programmes] [graine] [taille des fonctions] [arm64]
//
// « arm64 » éprouve le générateur de l'autre processeur. S'il n'est pas celui de cet ordinateur, la variable GALLOP_QEMU donne le programme qui
// l'imite, comme qemu-aarch64.
//
// Chaque programme est fait de fonctions tirées au hasard, écrites en instructions simples (compiler/m_ir.gp). Elles sont d'abord suivies
// une à une par un petit interprète, puis traduites, et l'exécutable doit donner les mêmes nombres. L'un de ses deux blocs de données est rangé
// comme ce qui appartient à une tâche.
//
// Les autres blocs imitent ce que fait un vrai programme : deux objets, deux débuts de tableau et leurs éléments, chacun lu et changé comme
// l'annonce About (compiler/m_ir.gp). Un indice y est toujours vérifié, et une adresse peut-être nulle n'est lue qu'après un test : une
// lecture faite trop tôt arrête le programme.
import m_arm64;
import m_elf;
import m_ir;
import m_machine;
import m_optimize;
import m_ranges;
import m_registers;
import m_select_arm64;
import m_select_x64;
import m_x64;
import system;

let FUNCTIONS = 14;         // par programme ; chacune n'appelle que les suivantes
let BUDGET = 3_000_000;     // d'instructions suivies par l'interprète : au-delà, le programme ne sert à rien
let BLOCK_SIZE = 256;
let RESULTS = 3;            // le bloc des résultats ; les données sont dans les blocs 1 et 2
let HEADS = [4, 5];         // des débuts de tableau : une longueur, de 8 à 15, puis un nombre
let OBJECTS = [6, 7];
let ITEMS = 8;              // les éléments, 8 nombres
let COUNTS = 9;             // des nombres de références
let BLOCKS = 9;
let POINTERS = 10;          // l'adresse de chacun des précédents
struct FieldPlace { at: int; size: int; }
method(FieldPlace) someField() {
    let at = pick([0, 8, 16, 20, 24]);
    return FieldPlace { at: at, size: match (at) { 16 => 4; 20 => 1; else => 8; } };
}

exception TooLong { }
exception Overflow { }        // un calcul dépasse ce que contient un int : le programme s'arrête
exception Broken { }        // le programme inventé ferait ce qui ne doit pas arriver : une vérification qui échoue

let WHOLES = [Step.Add, Step.Subtract, Step.Multiply, Step.And, Step.Or, Step.Xor];
let SHIFTS = [Step.ShiftLeft, Step.ShiftRight, Step.ShiftZero];
let DIVISIONS = [Step.Divide, Step.Modulo, Step.DivideWhole, Step.ModuloWhole];
let REAL_STEPS = [Step.RealAdd, Step.RealSubtract, Step.RealMultiply, Step.RealDivide];
let TESTS = [Test.Equal, Test.NotEqual, Test.Less, Test.GreaterEqual, Test.LessEqual, Test.Greater, Test.Below, Test.AboveEqual,
    Test.BelowEqual, Test.Above];
let OVERS = [Test.AddOver, Test.AddFits, Test.SubOver, Test.SubFits, Test.MulOver, Test.MulFits];
let REAL_TESTS = [Test.Equal, Test.NotEqual, Test.Less, Test.GreaterEqual, Test.LessEqual, Test.Greater];
let SIZES = [1, 2, 4, 8, -1, -2, -4];
let ODD = [0, 1, -1, 2, 3, 5, 7, 8, 9, 63, 64, 127, 128, 255, 256, -128, -129, 65535, 0xFFFFFFFF, 0x7FFFFFFF, 0x80000000, -0x80000000, -0x80000001,
    0x123456789ABCDEF, 1 << 63, ~(1 << 63)];

// --- Le hasard ---

private method(T) pick<T>(t: T[]) { return t[random(0..<t.length)]; }

class Writer {
    let all: Routine[];
    let r: Routine;
    let wholes: int[] = [];         // ses variables
    let reals: int[] = [];
    let slots: int[] = [];
    let objects: int[] = [];        // des variables qui contiennent l'adresse d'un objet
    let maybes: int[] = [];         // de même, ou 0
    let heads: int[] = [];          // l'adresse d'un début de tableau
    let items: int[] = [];          // celle des éléments
    let indexes: int[] = [];        // des indices, de 0 à 7
    let fields: FieldPlace[] = [];  // les champs dont se sert surtout cette fonction
    let plains: int[] = [];         // des emplacements dont personne ne prend l'adresse : un nombre, un nombre à virgule, un octet, un nombre
    let options: int[] = [];        // des valeurs « int? » : un nombre, puis 1 s'il compte ; à 0, le nombre n'est peut-être jamais écrit
    let isReader: bool;             // elle ne change que ce qu'elle garde pour elle
    let isPlainLoop: bool;          // elle fait surtout des boucles sur des objets et des tableaux, comme un vrai programme
    let size: int;                  // le nombre d'étapes à écrire, au plus
    var lent: int = NONE;           // l'adresse d'une struct de 64 octets, que lui donne celle qui l'appelle
    var left: int = 0;
    var failure: int = NONE;        // là où s'arrête le programme quand une vérification échoue : cela n'arrive jamais

    method(int) someNumber() { return if (random(1..3) == 1) pick(ODD.copy()) else random(-100..100); }

    method(int) whole() {
        if (random(1..5) == 1) { return r.number(someNumber()); }
        return pick(wholes);
    }

    method(int) real() {
        if (random(1..6) == 1) { return r.real(pick([0.0, 1.0, -1.5, 0.1, 1e300, 1e-300, 123456.75]), 8); }
        return pick(reals);
    }

    method(Spot) spot(size: int) {
        let base = if (random(1..3) == 1) blockBase(random(1..2)) else someSlot();
        let bytes = max(size, -size);
        match (random(1..5)) {
            1 => return Spot { base: base, offset: random(0..64 - bytes) };
            5 => {      // une adresse d'avant le début, que l'indice ramène dedans
                let more = pick([1, 40, 700]);
                let index = r.applyNumber(Step.Add, r.applyNumber(Step.And, pick(wholes), 7), more);
                return Spot { base: base, index: index, scale: 8, offset: random(0..8 - bytes) - more * 8 };
            }
            2 => {
                let index = r.applyNumber(Step.And, pick(wholes), 7);
                return Spot { base: base, index: index, scale: pick([1, 2, 4, 8]), offset: random(0..64 - 56 - bytes) };
            }
            3 => return Spot { base: r.address(Spot { base: base, offset: 8 }), offset: random(-8..56 - bytes) };
            else => {
                let index = r.applyNumber(Step.And, pick(wholes), 15);
                let start = r.address(Spot { base: base, offset: 4 });
                return Spot { base: start, index: index, scale: 2, offset: random(-4..20) };
            }
        }
    }

    method(int) someSlot() { return if (lent != NONE && random(1..3) == 1) lent else if (slots.length > 0) slotBase(pick(slots)) else blockBase(random(1..2)); }

    method setWhole(value: int) { r.copy(pick(wholes), value); }

    method step() {
        left--;
        if (lent != NONE && random(1..5) == 1) { useLent(); return; }
        var kind = random(1..40);
        while (isReader && kind > 18 && kind < 25) { kind = random(1..40); }
        if (random(1..12) == 1) { answer(); return; }
        if (isPlainLoop && kind > 7) { if (kind == 8) { call(); } else { typedStep(); } return; }
        if (kind > 25) { typedStep(); return; }
        match (kind) {
            1, 2, 3 => r.applyTo(pick(wholes), pick(WHOLES.copy()), whole(), whole());
            4, 5 => sure(pick(wholes), pick([Step.Add, Step.Add, Step.Subtract, Step.Multiply]), whole(), pick(wholes));
            6 => {
                let count = if (random(1..2) == 1) r.number(random(0..63)) else r.applyNumber(Step.And, pick(wholes), 63);
                r.applyTo(pick(wholes), pick(SHIFTS.copy()), whole(), count);
            }
            7 => {      // un diviseur qui ne vaut ni 0 ni -1
                let by = if (random(1..2) == 1) r.number(pick([2, 3, 7, 10, -5, 1000])) else r.applyNumber(Step.Or, r.applyNumber(Step.And, whole(), 0xFFFFF), 1);
                r.applyTo(pick(wholes), pick(DIVISIONS.copy()), whole(), by);
            }
            8 => setWhole(r.apply(Step.MultiplyHigh, whole(), pick(wholes)));
            9 => setWhole(r.alone(pick([Step.Negate, Step.Invert]), whole()));
            10 => setWhole(r.alone(pick([Step.LowestBit, Step.HighestBit]), r.applyNumber(Step.Or, whole(), pick([1, 64, 4096]))));
            11 => r.copy(pick(reals), r.applyReal(pick(REAL_STEPS.copy()), real(), real(), 8));
            12 => r.copy(pick(reals), r.applyReal(pick(REAL_STEPS.copy()), real(), real(), 8));
            13 => {     // sur 4 octets, puis de nouveau sur 8
                let a = r.aloneReal(Step.Resize, real(), 8); let b = r.aloneReal(Step.Resize, real(), 8);
                let c = r.applyReal(pick(REAL_STEPS.copy()), a, b, 4);
                r.copy(pick(reals), r.aloneReal(Step.Resize, c, 4));
            }
            14 => {
                match (random(1..3)) {
                    1 => r.copy(pick(reals), r.aloneReal(if (random(1..2) == 1) Step.RealNegate else Step.RealAbsolute, real(), 8));
                    2 => r.copy(pick(reals), r.aloneReal(Step.SquareRoot, real(), 8));
                    else => r.copy(pick(reals), r.aloneReal(Step.ToReal, whole(), 8));
                }
            }
            15 => setWhole(r.wholeOf(real(), 8));
            16 => setWhole(r.setIf(pick(TESTS.copy()), whole(), pick(wholes)));
            17 => setWhole(r.setIfReal(pick(REAL_TESTS.copy()), real(), real(), 8));
            18 => { let size = pick(SIZES.copy()); setWhole(r.load(spot(size), size)); }
            19, 20 => { let size = pick([1, 2, 4, 8]); r.store(spot(size), whole(), size); }
            21 => {
                let size = pick([1, 2, 4, 8]);
                r.addNumber(spot(size), random(-100..100), size);
            }
            22 => {
                let to = r.address(Spot { base: someSlot() }); let from = r.address(Spot { base: blockBase(random(1..2)) });
                let count = if (random(1..2) == 1) r.number(random(0..64)) else r.applyNumber(Step.And, pick(wholes), 63);
                if (random(1..2) == 1) { r.emit(Ins { step: Step.MoveBytes, a: to, b: from, c: count }); }
                else { r.emit(Ins { step: Step.FillBytes, a: to, b: r.applyNumber(Step.And, whole(), 255), c: count }); }
            }
            24 => r.emit(Ins { step: Step.Order });
            23 => {     // d'un seul geste : ARM64 veut alors une adresse multiple de 8, comme en ont tous les verrous du moteur
                let base = if (random(1..2) == 1) blockBase(random(1..2)) else someSlot();
                let at = r.address(Spot { base: base, offset: random(1..6) * 8 });
                let n = random(-1..1) * 8;
                if (random(1..2) == 1) { r.emit(Ins { step: Step.AddTogether, a: at, n: n, c: pick(wholes) }); return; }
                let to = r.register();
                r.emit(Ins { step: Step.Exchange, to: to, a: at, n: n, c: whole(), size: 4 });
                setWhole(to);
            }
            else => call();
        }
    }

    // Un calcul qui part ailleurs s'il dépasse ce que contient un int. Là-bas, rien n'a encore changé, pas même le registre du résultat.
    method sure(to: int, step: Step, a: int, b: int) {
        let far = r.label(); let back = r.label();
        let first = if (random(1..6) == 1) b else a; let second = if (random(1..6) == 1) a else b;       // parfois un autre calcul que celui qui suit
        r.branch(if (random(1..8) == 1) opposite(overTest(step)) else overTest(step), first, second, far);
        r.applyTo(to, step, a, b);
        if (random(1..3) == 1) { step_(); }
        r.place(back);
        r.away(far, () => {
            r.applyTo(pick(wholes), Step.Xor, a, b);
            if (random(1..2) == 1) { r.applyTo(pick(wholes), Step.Subtract, to, pick(wholes)); }
            r.jump(back);
        });
    }
    private method step_() { if (left > 0) { step(); } }

    // De même, mais il arrête le programme, comme le font tous ceux d'un vrai programme : voir writeSure, dans m_writer.gp.
    method(int) added(to: int, a: int, b: int) {
        if (isSure) {
            let far = r.label();
            r.branch(Test.AddOver, a, b, far);
            r.away(far, () => { r.call(NONE, FUNCTIONS - 1, [a, b, r.number(43), r.address(Spot { base: blockBase(1) })]); r.stop(); });
        }
        r.applyTo(to, Step.Add, a, b);
        return to;
    }
    var isSure: bool = false;

    // Une réponse rangée selon un chemin, puis demandée aussitôt après, comme « d[k] ?? 0 ». Parfois un seul des chemins la connaît, ou la demande
    // porte sur autre chose.
    method answer() {
        let flag = r.register(); let value = r.register();
        let given = () => if (random(1..5) == 1) pick(wholes) else r.number(pick([0, 1, 1, 256, 257, -1]));
        r.copy(value, whole());
        r.copy(flag, given());
        let end = r.label(); let middle = r.label();
        if (random(1..4) == 1) { r.branch(pick(TESTS.copy()), pick(wholes), whole(), middle); }
        if (random(1..6) == 1) { r.branchNumber(Test.Equal, flag, pick([0, 1]), end); }
        r.branch(pick(TESTS.copy()), pick(wholes), whole(), end);
        if (random(1..2) == 1) { r.copy(value, whole()); r.copy(flag, given()); } else { r.copy(flag, given()); setWhole(whole()); }
        if (random(1..4) == 1) {
            r.branch(pick(TESTS.copy()), pick(wholes), whole(), end);
            r.copy(flag, given());
        }
        r.place(middle);            // on arrive aussi ici d'ailleurs, avec une autre réponse
        if (random(1..2) == 1) { setWhole(whole()); }
        r.place(end);
        let asked = if (random(1..3) == 1) flag else r.applyNumber(Step.And, flag, pick([255, 255, 1, 0xFFFFFFFF]));
        let no = r.label();
        r.branchNumber(pick([Test.Equal, Test.Equal, Test.NotEqual, Test.Less, Test.Greater]), asked, pick([0, 0, 1]), no);
        setWhole(value);
        if (random(1..3) == 1) { setWhole(asked); }
        if (random(1..2) == 1) {
            let done = r.label();
            r.jump(done);
            r.place(no);
            setWhole(whole());
            r.place(done);
        } else { r.place(no); }
        if (random(1..4) == 1) { setWhole(flag); }
    }

    method useLent() {
        let place = Spot { base: lent, offset: pick([0, 8, 24]) };
        if (isReader || random(1..3) != 1) { use(r.load(place)); } else { r.store(place, whole()); }
    }

    method call() {
        if (r.id + 1 >= all.length) { return; }
        let others = all.slice(r.id + 1).filter(o => !(isReader || isPlainLoop) || onlyReads(o.id));
        if (others.length == 0) { return; }
        let other = pick(others);
        let args: int[] = [];
        let given = someSlot();         // une struct est donnée par son adresse
        for (let p in other.params) {
            args.push(if (p == 0 && isLent(other.id)) r.address(Spot { base: given }) else if (other.reals[p]) real() else whole());
        }
        let isReal = returnsReal(other.id);
        let to = r.register(isReal);
        if (!isReader && random(1..3) == 1) {
            let code = r.register();
            r.emit(Ins { step: Step.Function, to: code, n: other.id });
            r.callAt(to, code, args);
        } else { r.call(if (random(1..8) == 1) NONE else to, other.id, args); if (r.code.last().to == NONE) { return; } }
        r.copy(pick(if (isReal) reals else wholes), to);
        if (random(1..(if (onlyReads(other.id)) 2 else 8)) == 1) {         // une seconde fois, avec les mêmes arguments ou presque
            if (random(1..2) == 1) { r.applyTo(pick(wholes), pick(WHOLES.copy()), whole(), whole()); }
            else if (isLent(other.id) && (!isReader || isSlot(given))) { r.store(Spot { base: given, offset: pick([0, 8, 24]) }, whole()); }
            else if (random(1..2) == 1 && !isReader) { for (let at in [0, 8, 24]) { r.addNumber(field(pick(objects), FieldPlace { at: at, size: 8 }), random(1..9), 8); } }
            let again = r.register(isReal);
            r.call(again, other.id, args);
            r.copy(pick(if (isReal) reals else wholes), again);
        }
    }

    // --- Ce que fait un vrai programme ---

    method(Spot) field(object: int, f: FieldPlace) {
        if (random(1..4) != 1) { return Spot { base: object, offset: f.at, about: About.Field }; }
        return Spot { base: r.address(Spot { base: object, offset: 8 }), offset: f.at - 8, about: About.Part };     // une struct rangée dans l'objet
    }

    // Ce que l'on vient de lire sert dans un calcul, ou devient la valeur d'une variable.
    method use(value: int) { setWhole(if (random(1..4) == 1) value else r.apply(pick(WHOLES.copy()), pick(wholes), value)); }

    // Un objet, un début de tableau ou des éléments dont l'adresse n'est connue qu'en la lisant, comme dans un vrai programme.
    method(int) pointer(block: int) {
        return if (random(1..4) == 1) r.address(Spot { base: blockBase(block) }) else r.load(Spot { base: blockBase(POINTERS), offset: block * 8 });
    }

    // L'adresse d'un élément, une fois son indice vérifié.
    method(Spot) item() {
        let index = match (random(1..5)) { 1 => r.applyNumber(Step.And, pick(wholes), 7); 2 => r.number(random(0..7)); else => pick(indexes); };
        if (!isReader) {        // arrêter le programme, c'est déjà changer quelque chose
            let length = r.load(Spot { base: pick(heads), about: About.Head });
            r.branch(Test.AboveEqual, index, length, failure);
        }
        return Spot { base: pick(items), index: index, scale: 8, about: About.Item };
    }

    method useField(object: int) {
        let f = if (random(1..4) == 1) someField() else fields.pick();
        if (isReader || random(1..5) <= 3) { use(r.load(field(object, f), if (random(1..6) == 1 && f.size < 8) -f.size else f.size)); }
        else if (random(1..3) == 1) { r.addNumber(field(object, f), random(-9..9), f.size); }
        else { r.store(field(object, f), whole(), f.size); }
    }

    // Une boucle qui s'arrête si l'adresse est nulle, et ne s'en sert qu'ensuite.
    method leaveIfNull(end: int) {
        let maybe = pick(maybes);
        if (random(1..2) == 1) { r.branchNumber(Test.Equal, maybe, 0, end); }
        else {
            // Le test ne se fait que si un nombre est impair, et l'on ne continue que dans ce cas.
            let isOdd = r.applyNumber(Step.And, pick(wholes), 1);
            let skip = r.label();
            r.branchNumber(Test.Equal, isOdd, 0, skip);
            r.branchNumber(Test.Equal, maybe, 0, end);
            r.place(skip);
            r.branchNumber(Test.Less, isOdd, 1, end);
        }
        useField(maybe);
    }

    method typedStep() {
        let canWrite = !isReader;
        var kind = random(1..15);
        if ((kind is 5 or 6) && isPlainLoop && random(1..5) != 1) { kind = random(7..15); }     // presque toujours les mêmes objets
        match (kind) {
            1, 2, 3 => useField(pick(objects));
            5 => r.copy(pick(objects), if (random(1..2) == 1) pick(objects) else pointer(pick(OBJECTS.copy())));
            6 => r.copy(pick(maybes), r.apply(Step.Multiply, pick(objects), r.applyNumber(Step.And, pick(wholes), 1)));
            7, 8 => {
                let maybe = pick(maybes); let end = r.label();
                r.branchNumber(Test.Equal, maybe, 0, end);
                useField(maybe);
                if (random(1..2) == 1) { useField(maybe); }
                r.place(end);
            }
            9 => {
                let head = pick(heads);
                if (canWrite && random(1..2) == 1) { r.store(Spot { base: head, about: About.Head }, r.applyNumber(Step.Or, r.applyNumber(Step.And, whole(), 7), 8)); }
                else if (canWrite && random(1..2) == 1) { r.store(Spot { base: head, offset: 8, about: About.Head }, whole()); }
                else { use(r.load(Spot { base: head, offset: pick([0, 8]), about: About.Head })); }
            }
            10, 11 => {
                let place = item();
                if (canWrite && random(1..2) == 1) { r.store(place, whole()); } else { use(r.load(place)); }
            }
            12 => {
                let place = Spot { base: r.address(Spot { base: blockBase(COUNTS) }), offset: pick([0, 4]), about: About.Count };
                if (canWrite) { r.addNumber(place, random(-1..1), 4); } else { use(r.load(place, 4)); }
            }
            4, 13 => useOption();
            14 => { if (isPlainLoop && random(1..2) == 1) { r.copy(pick(indexes), r.applyNumber(Step.And, pick(wholes), 7)); } else { usePlain(); } }
            else => usePlain();
        }
    }

    method useOption() {
        if (options.length == 0) { usePlain(); return; }
        let base = slotBase(pick(options));
        let isThere = Spot { base: base, offset: 8 };
        match (random(1..5)) {
            1 => r.store(isThere, r.number(0), 1);
            2 => { r.store(Spot { base: base }, whole()); r.store(isThere, r.number(1), 1); }
            3 => {      // une autre reçoit la même valeur, même absente
                let to = slotBase(pick(options));
                let value = r.load(Spot { base: base }); let there = r.load(isThere, 1);
                r.store(Spot { base: to }, value);
                r.store(Spot { base: to, offset: 8 }, there, 1);
            }
            else => {
                let end = r.label();
                r.branchNumber(Test.Equal, r.load(isThere, 1), 0, end);
                use(r.load(Spot { base: base }));
                r.place(end);
            }
        }
    }

    // Une struct ou une valeur T? : ses parties, une par une, ou toutes à la fois.
    method usePlain() {
        if (plains.length == 0) { return; }
        let base = slotBase(pick(plains));
        match (random(1..6)) {
            1 => r.store(Spot { base: base, offset: pick([0, 24]) }, whole());
            2 => use(r.load(Spot { base: base, offset: pick([0, 24]) }));
            3 => {
                if (random(1..2) == 1) { r.emit(Ins { step: Step.Store, a: base, n: 8, c: pick(reals) }); }
                else { r.copy(pick(reals), r.load(Spot { base: base, offset: 8 }, 8, true)); }
            }
            4 => { if (random(1..2) == 1) { r.store(Spot { base: base, offset: 16 }, whole(), 1); } else { use(r.load(Spot { base: base, offset: 16 }, 1)); } }
            5 => r.addNumber(Spot { base: base, offset: pick([0, 24]) }, random(-9..9), 8);
            else => {
                let to = slotBase(pick(plains));
                for (let k in 0..<4) { r.store(Spot { base: to, offset: k * 8 }, r.load(Spot { base: base, offset: k * 8 })); }
            }
        }
    }

    method prepareTyped() {
        if (!isReader) {
            failure = r.label();
            r.away(failure, () => {
                r.emit(Ins { step: Step.System, to: NONE, c: r.list([r.number(60), r.number(3)]) });
                r.stop();
            });
        }
        for (let _ in 1..random(1..3)) { objects.push(r.copyOf(pointer(pick(OBJECTS.copy())))); }
        for (let _ in 1..random(1..2)) { maybes.push(r.copyOf(if (random(1..2) == 1) r.number(0) else pick(objects))); }
        for (let _ in 1..random(1..2)) { heads.push(r.copyOf(pointer(pick(HEADS.copy())))); }
        for (let _ in 1..2) { indexes.push(r.copyOf(r.applyNumber(Step.And, pick(wholes), 7))); fields.push(someField()); }
        items.push(r.copyOf(pointer(ITEMS)));
        for (let _ in 1..random(1..3)) {
            let s = r.slot(16);
            options.push(s);
            r.store(Spot { base: slotBase(s), offset: 8 }, r.number(0), 1);
        }
        for (let _ in 1..random(0..2)) {
            let s = r.slot(32);
            plains.push(s);
            for (let at in [0, 16, 24]) { r.store(Spot { base: slotBase(s), offset: at }, pick(wholes)); }
            r.emit(Ins { step: Step.Store, a: slotBase(s), n: 8, c: pick(reals) });
        }
    }

    // Une fonction qui s'appelle elle-même commence par raccourcir ce qui compte ses appels. Ce qu'elle renvoie quand il n'en reste rien :
    method startAgain(count: int, isTwice: bool) {
        r.applyTo(count, Step.ShiftZero, count, r.number(if (isTwice) random(20..40) else random(6..30)));
        let more = r.label();
        r.branchNumber(Test.NotEqual, count, 0, more);
        r.leave(if (random(1..2) == 1) r.number(someNumber()) else pick(r.params.filter(p => !r.reals[p])));
        r.place(more);
    }
    method callAgain(count: int, isTwice: bool) {
        let given = r.params.filter(p => !r.reals[p]);
        let again = () => {
            let args: int[] = [];
            for (let p in r.params) { args.push(if (p == count) count else if (r.reals[p]) real() else if (random(1..2) == 1) pick(given) else whole()); }
            let to = r.register();
            r.call(to, r.id, args);
            return to;
        };
        var result = NONE;
        if (isTwice) { let first = again(); result = r.apply(pick([Step.Add, Step.Xor]), first, again()); }
        else {
            let before = r.apply(Step.Xor, whole(), pick(wholes));
            result = again();
            for (let _ in 1..random(0..2)) {
                match (random(1..7)) {
                    1 => { result = r.apply(Step.Add, before, result); }
                    2 => { result = r.apply(Step.Add, result, pick(wholes)); }
                    3 => { result = r.applyNumber(Step.Add, result, random(-3..3)); }
                    4 => { let late = r.number(pick([1 << 40, 5, -7])); result = r.apply(Step.Add, result, late); }       // rangé après l'appel
                    5 => { let more = r.applyNumber(Step.Add, result, 1); result = r.apply(Step.Add, more, result); }     // compté deux fois
                    6 => { let old = r.copyOf(result); if (random(1..4) == 1) { r.copy(old, r.number(3)); } result = r.apply(Step.Add, old, whole()); }
                    else => { if (random(1..3) == 1) { result = r.apply(Step.Subtract, before, result); } }
                }
            }
        }
        r.leave(result);
        r.finish();
    }

    // Une petite fonction qui s'appelle plusieurs fois, sans boucle ni emplacement : celles que changent m_recursion.gp et m_optimize.gp.
    method runShort() {
        let given = r.params.filter(p => !r.reals[p]);
        let count = given[0];
        let n = r.applyNumber(Step.And, count, pick([7, 7, 15]));       // chaque appel en donne un plus petit
        let more = r.label();
        r.branchNumber(Test.GreaterEqual, n, 2, more);
        if (random(1..3) == 1) { r.copy(pick(given), r.number(someNumber())); }
        r.leave(if (random(1..2) == 1) r.number(someNumber()) else pick(given));
        r.place(more);
        for (let p in r.params) { if (p != count) { (if (r.reals[p]) reals else wholes).push(p); } }
        wholes.push(n);
        reals.push(r.real(0.5, 8));
        for (let _ in 1..random(1..3)) { wholes.push(r.copyOf(whole())); }
        let again = () => {
            let args: int[] = [];
            for (let p in r.params) {
                args.push(if (p == count) (match (random(1..5)) { 1 => r.applyNumber(Step.ShiftZero, n, 1); 2, 3 => r.applyNumber(Step.Subtract, n, 2); else => r.applyNumber(Step.Subtract, n, 1); })
                    else if (r.reals[p]) real() else whole());
            }
            let to = r.register();
            r.call(to, r.id, args);
            return to;
        };
        let between = () => {
            match (random(1..(if (isReader) 4 else 6))) {
                1 => { r.applyTo(pick(wholes.filter(v => v != n)), pick(WHOLES.copy()), whole(), pick(wholes)); }
                2 => { wholes.push(r.apply(Step.Add, pick(wholes), whole())); }
                3 => { wholes.push(r.address(Spot { base: pick(wholes), index: pick(wholes), scale: pick([2, 8]) })); }
                5 => { r.store(Spot { base: blockBase(random(1..2)), offset: random(0..7) * 8 }, pick(wholes)); }
                6 => { r.addNumber(Spot { base: blockBase(random(1..2)), offset: random(0..7) * 8 }, random(-3..3), 8); }
                else => {}
            }
        };
        isSure = !isReader && r.id < FUNCTIONS - 1 && random(1..2) == 1;
        let calls = random(1..3);
        for (let k in 1..calls) {
            if (random(1..3) == 1) { between(); }
            let result = again();
            let sum = pick(wholes.filter(v => v != n));
            match (random(1..(if (k == calls) 8 else 6))) {
                1, 2 => { added(sum, sum, result); }
                3 => { between(); added(sum, sum, result); }
                4 => {
                    let skip = r.label();
                    branch(skip);
                    let known = wholes.length;
                    if (random(1..2) == 1) { between(); }
                    added(sum, sum, result);
                    while (wholes.length > known) { wholes.pop(); }       // calculé d'un seul côté
                    r.place(skip);
                }
                5 => {
                    let skip = r.label();
                    branch(skip);
                    r.leave(if (random(1..2) == 1) result else added(r.register(), result, pick(wholes)));
                    r.place(skip);
                    wholes.push(result);
                }
                6 => { wholes.push(result); }
                else => {
                    var all = result;
                    for (let _ in 1..random(0..3)) { all = added(r.register(), if (random(1..2) == 1) all else pick(wholes), if (random(1..4) == 1) r.number(someNumber()) else all); }
                    r.leave(all);
                    r.finish();
                    return;
                }
            }
        }
        r.leave(added(r.register(), pick(wholes), wholes.last()));
        r.finish();
    }

    method branch(label: int) {
        if (random(1..3) == 1) { r.branchReal(pick(REAL_TESTS.copy()), real(), real(), label, 8, random(1..2) == 1); return; }
        r.branch(if (random(1..8) == 1) pick(OVERS.copy()) else pick(TESTS.copy()), whole(), pick(wholes), label);
    }

    method block(depth: int) {
        for (let _ in 1..random(1..5)) {
            if (left <= 0) { return; }
            let kind = if (isPlainLoop && random(1..3) == 1) 2 else random(1..9);
            if (kind == 1 && depth < 4) {
                let no = r.label(); let end = r.label();
                branch(no);
                block(depth + 1);
                if (random(1..3) != 1) { r.jump(end); }
                r.place(no);
                block(depth + 1);
                r.place(end);
            } else if (kind == 2 && depth < 3) {
                let count = r.copyOf(r.number(random(1..6)));
                r.depth++;
                let start = r.label(); let end = r.label();
                r.place(start);
                if (random(1..3) == 1) { leaveIfNull(end); }
                block(depth + 1);
                if (random(1..3) == 1) { branch(end); }
                block(depth + 1);
                r.applyTo(count, Step.Subtract, count, r.number(1));
                r.branch(Test.Greater, count, r.number(0), start);
                r.depth--;
                r.place(end);
            } else if (kind == 3) {         // un détour, écrit après tout le reste
                let far = r.label(); let back = r.label();
                branch(far);
                r.place(back);
                r.away(far, () => {
                    for (let _ in 1..random(1..4)) { step(); }
                    r.jump(back);
                });
            } else if (kind == 5) {         // un saut par-dessus un autre
                let skip = r.label(); let end = r.label();
                branch(skip);
                r.jump(end);
                r.place(skip);
                step();
                r.place(end);
            } else if (kind == 6 && depth < 2) { twoLoops(depth);
            } else if (kind == 7 && depth < 3) { knownLoop(depth);
            } else if (kind == 4 && !isReader && !isPlainLoop) {
                let size = pick([4, 8]); let end = r.label();
                let place = Spot { base: if (random(1..2) == 1) blockBase(random(1..2)) else someSlot(), offset: random(0..56) };
                if (random(1..2) == 1) { r.store(place, r.number(1), size); }
                r.countDown(place, size, end);
                step();
                r.place(end);
            } else { for (let _ in 1..random(1..4)) { step(); } }
        }
    }

    // Une boucle dont on connaît d'avance tous les tours, et dont le compteur sert partout : avant et après avoir avancé, à l'écart, et une fois la boucle
    // finie. Voir m_turns.gp.
    method knownLoop(depth: int) {
        let first = random(-3..4); let by = pick([1, 1, 1, 2, 3, -1, -2]); let turns = random(1..9);
        let last = first + by * turns;
        let i = r.copyOf(r.number(first));
        let useIt = () => { if (random(1..2) == 1) { use(if (random(1..3) == 1) r.apply(pick(WHOLES.copy()), i, pick(wholes)) else i); } };
        let stops = (label: int, isStop: bool) => {
            let test = if (random(1..4) == 1) Test.Equal else if (by > 0) Test.GreaterEqual else Test.LessEqual;
            r.branch(if (isStop) test else opposite(test), i, r.number(last), label);
        };
        let top = r.label(); let next = r.label(); let end = r.label();
        let isFirst = random(1..2) == 1;            // le test se fait au début de chaque tour, ou à la fin
        r.depth++;
        r.place(top);
        if (isFirst) { stops(end, true); }
        useIt();
        if (random(1..4) == 1) { branch(end); }
        if (random(1..4) == 1) { leaveIfNull(if (random(1..2) == 1) next else end); }
        if (random(1..3) == 1) {
            let far = r.label(); let back = r.label();
            branch(far);
            r.place(back);
            let to = pick([back, next, end]);
            r.away(far, () => { use(i); step(); r.jump(to); });
        }
        block(depth + 1);
        if (random(1..4) == 1) { branch(next); }
        useIt();
        r.place(next);
        r.applyTo(i, Step.Add, i, r.number(by));
        useIt();
        if (isFirst) { r.jump(top); } else { stops(top, false); }
        r.depth--;
        r.place(end);
        useIt();
    }

    // Deux boucles l'une dans l'autre. Quand l'adresse est nulle, la petite recommence ; et quand elle a fini, la grande aussi, ou les deux.
    method twoLoops(depth: int) {
        let count = r.copyOf(r.number(random(2..5))); let inner = r.copyOf(r.number(random(2..9)));
        let start = r.label(); let end = r.label();
        r.depth++;
        r.place(start);
        r.applyTo(count, Step.Subtract, count, r.number(1));
        r.branch(Test.Less, count, r.number(0), end);
        if (random(1..2) == 1) { step(); }
        r.depth++;
        let again = r.label();
        r.place(again);
        r.applyTo(inner, Step.Subtract, inner, r.number(1));
        r.branch(Test.Less, inner, r.number(0), if (random(1..2) == 1) start else end);
        let maybe = pick(maybes);
        r.branchNumber(Test.Equal, maybe, 0, again);
        useField(maybe);
        if (random(1..2) == 1) { block(depth + 2); }
        if (random(1..2) == 1) { branch(again); }
        r.depth -= 2;
        r.branch(pick([Test.GreaterEqual, Test.Greater]), inner, r.number(random(0..3)), if (random(1..4) == 1) again else start);
        r.place(end);
    }

    // Une fonction peut commencer par une boucle, qui se sert tout de suite de ses paramètres.
    method startWithLoop() {
        let given = r.params.filter(p => !r.reals[p] && p != lent);
        if (given.length < 2) { return; }
        let count = given[0]; let other = pick(given.slice(1));
        r.depth++;
        let start = r.label();
        r.place(start);
        r.applyTo(count, Step.ShiftZero, count, r.number(random(5..20)));
        r.applyTo(other, pick(WHOLES.copy()), pick(given), count);
        r.branch(Test.NotEqual, count, r.number(0), start);
        r.depth--;
        wholes.push(other);
    }

    method run() {
        if (isLent(r.id)) { lent = 0; }
        let isAgain = r.id % 3 == 1 && !returnsReal(r.id) && r.params.any(p => !r.reals[p]);
        let isTwice = random(1..3) == 1;
        if (isAgain && random(1..3) != 1) { runShort(); return; }
        let count = if (isAgain) r.params.find(p => !r.reals[p])! else NONE;
        if (isAgain) { startAgain(count, isTwice); }
        else if (random(1..3) == 1) { startWithLoop(); }
        for (let p in r.params) { if (random(1..2) == 1) { if (p != count && p != lent) { (if (r.reals[p]) reals else wholes).push(p); } } }
        for (let _ in 1..random(2..14)) { wholes.push(r.copyOf(r.number(someNumber()))); }
        for (let _ in 1..random(1..9)) { reals.push(r.copyOf(r.real(double(random(-50..50)) / 4, 8))); }
        for (let _ in 1..(if (isAgain && random(1..4) != 1) 0 else random(1..3))) {
            let s = r.slot(64);
            slots.push(s);
            for (let i in 0..<8) { r.store(Spot { base: slotBase(s), offset: i * 8 }, pick(wholes)); }
        }
        prepareTyped();
        left = random(1..(if (isAgain) max(size / 4, 1) else size));
        while (left > 0) { block(0); }
        if (isAgain) { callAgain(count, isTwice); return; }
        if (returnsReal(r.id)) {
            var sum = reals[0];
            for (let x in reals.slice(1)) { sum = r.applyReal(Step.RealAdd, sum, x, 8); }
            r.leave(sum);
            r.finish();
            return;
        }
        var sum = r.number(17);
        for (let x in wholes) { sum = r.apply(Step.Add, r.applyNumber(Step.Multiply, sum, 31), x); }
        for (let x in reals) { sum = r.apply(Step.Xor, r.applyNumber(Step.Multiply, sum, 33), r.wholeOf(x, 8)); }
        for (let s in slots) { for (let i in 0..<8) { sum = r.apply(Step.Xor, sum, r.load(Spot { base: slotBase(s), offset: i * 8 })); } }
        for (let s in plains) { for (let at in [0, 24]) { sum = r.apply(Step.Xor, sum, r.load(Spot { base: slotBase(s), offset: at })); } }
        r.leave(sum);
        r.finish();
    }
}

method(bool) returnsReal(id: int) { return id % 5 == 4; }
method(bool) onlyReads(id: int) { return id % 4 == 2; }
method(bool) isLent(id: int) { return id % 2 == 0 && id % 3 != 1; }          // son premier paramètre est l'adresse d'une struct

// --- L'interprète ---

let CODE = 1 << 40;             // l'« adresse » d'une fonction

class Interpreter {
    let all: Routine[];
    let memory: int[] = [];     // deux blocs de données, puis les emplacements des fonctions en cours
    var spent: int = 0;

    method(double) four(x: double) { return double(float(x)); }

    method(bool) compare(t: Test, a: int, b: int) {
        let low = 1 << 63;
        return match (t) {
            Equal => a == b; NotEqual => a != b; Less => a < b; GreaterEqual => a >= b; LessEqual => a <= b; Greater => a > b;
            Below => (a ^ low) < (b ^ low); AboveEqual => (a ^ low) >= (b ^ low);
            BelowEqual => (a ^ low) <= (b ^ low); Above => (a ^ low) > (b ^ low);
            else => isFar(stepOf(t), a, b) == (t is AddOver or SubOver or MulOver);
        };
    }
    // Le calcul exact, en deux moitiés de 32 bits, dépasse-t-il ce que contient un int ? Une autre façon de faire que isOverflow, qu'elle éprouve.
    method(bool) isFar(step: Step, a: int, b: int) {
        if (!(step is Multiply)) {
            let least = 1 << 63;
            let all = if (step is Add) wrap(a + b) else wrap(a - b);
            return ((a ^ all) & (if (step is Add) b ^ all else a ^ b) & least) != 0;
        }
        return wrap(high(a, b) - (if (a < 0) b else 0) - (if (b < 0) a else 0)) != wrap(a * b) >> 63;       // high ne regarde pas le signe
    }
    method(bool) compareReal(t: Test, a: double, b: double) {
        return match (t) {
            Equal => a == b; NotEqual => a != b; Less => a < b; GreaterEqual => a >= b; LessEqual => a <= b; else => a > b;
        };
    }

    method(int) divideWhole(a: int, b: int) {      // sans signe, bit par bit
        var rest = 0; var result = 0;
        for (let i in 63..0 by -1) {
            rest = rest << 1 | (a >> i & 1);
            if (compare(Test.AboveEqual, rest, b)) { rest = wrap(rest - b); result |= 1 << i; }
        }
        return result;
    }
    method(int) high(a: int, b: int) {
        let low = 0xFFFFFFFF;
        let a0 = a & low; let a1 = a >>> 32; let b0 = b & low; let b1 = b >>> 32;
        let middle = wrap(a1 * b0 + (a0 * b0 >>> 32));
        let other = wrap(a0 * b1 + (middle & low));
        return wrap(a1 * b1 + (middle >>> 32) + (other >>> 32));
    }

    // Le résultat de cette fonction va dans l'un de ces deux champs.

    var wholeResult: int = 0;
    var realResult: double = 0.0;

    method run(r: Routine, wholeArgs: int[], realArgs: double[]) {
        let ints = [0; r.reals.length]; let reals = [0.0; r.reals.length];
        var w = 0; var f = 0;
        for (let p in r.params) { if (r.reals[p]) { reals[p] = realArgs[f]; f++; } else { ints[p] = wholeArgs[w]; w++; } }
        let frame = memory.length;
        let places: int[] = [];
        for (let s in r.slots) { places.push(memory.length); memory.pushAll([0; s]); }
        let labels = [0; r.depths.length];
        for (let i, x in r.code) { if (x.step is Label) { labels[x.n] = i; } }
        let base = (a: int) => if (isBlock(a)) (blockOf(a) - 1) * BLOCK_SIZE else if (isSlot(a)) places[slotOf(a)] else ints[a];
        var i = 0;
        while (true) {
            let x = r.code[i];
            i++;
            spent++;
            if (spent > BUDGET) { throw TooLong { }; }
            let b = if (x.b >= 0) ints[x.b] else x.n;
            let a = if (x.a >= 0) ints[x.a] else 0;
            let at = if (x.step is Load or Store or StoreNumber or AddNumber or Address or CountDown)
                wrap(base(x.a) + (if (x.b >= 0) ints[x.b] * x.scale else 0) + x.n) else 0;
            let p = if (x.a >= 0) reals[x.a] else 0.0; let q = if (x.b >= 0) reals[x.b] else 0.0;
            match (x.step) {
                Nothing, Label => {}
                Number => ints[x.to] = x.n;
                Real => { let bytes: int[] = []; bytes.pushLittleInt(x.n, 8); reals[x.to] = bytes.littleDoubleAt(0, 8); }
                Copy => { if (r.reals[x.to]) { reals[x.to] = p; } else { ints[x.to] = a; } }
                Add => ints[x.to] = wrap(a + b);
                Subtract => ints[x.to] = wrap(a - b);
                Multiply => ints[x.to] = wrap(a * b);
                And => ints[x.to] = a & b;
                Or => ints[x.to] = a | b;
                Xor => ints[x.to] = a ^ b;
                ShiftLeft => ints[x.to] = a << b;
                ShiftRight => ints[x.to] = a >> b;
                ShiftZero => ints[x.to] = a >>> b;
                Divide => ints[x.to] = a / b;
                Modulo => ints[x.to] = a % b;
                DivideWhole => ints[x.to] = divideWhole(a, b);
                ModuloWhole => ints[x.to] = wrap(a - divideWhole(a, b) * b);
                MultiplyHigh => ints[x.to] = high(a, b);
                Negate => ints[x.to] = wrap(-a);
                Invert => ints[x.to] = ~a;
                LowestBit => ints[x.to] = a.lowestBit()!;
                HighestBit => { var n = 63; while ((a >>> n & 1) == 0) { n--; } ints[x.to] = n; }
                RealAdd => reals[x.to] = if (x.size == 4) four(p + q) else p + q;
                RealSubtract => reals[x.to] = if (x.size == 4) four(p - q) else p - q;
                RealMultiply => reals[x.to] = if (x.size == 4) four(p * q) else p * q;
                RealDivide => reals[x.to] = if (x.size == 4) four(p / q) else p / q;
                RealNegate => reals[x.to] = -p;
                RealAbsolute => reals[x.to] = abs(p);
                SquareRoot => reals[x.to] = sqrt(p);
                ToReal => reals[x.to] = double(a);
                ToWhole => ints[x.to] = if (p >= -9223372036854775808.0 && p < 9223372036854775808.0) int(p) else 1 << 63;
                Resize => reals[x.to] = if (x.size == 8) four(p) else p;
                Load => {
                    if (at < 0 || at >= memory.length) { throw Broken { }; }
                    if (r.reals[x.to]) { reals[x.to] = memory.littleDoubleAt(at, 8); continue; }
                    let size = max(x.size, -x.size);
                    let n = memory.littleIntAt(at, size);
                    ints[x.to] = if (x.size < 0) n << 64 - 8 * size >> 64 - 8 * size else n;
                }
                Store => {
                    if (r.reals[x.c]) {
                        let bytes: int[] = [];
                        bytes.pushLittleDouble(reals[x.c], 8);
                        for (let k in 0..<8) { memory[at + k] = bytes[k]; }
                    } else { write(at, ints[x.c], x.size); }
                }
                StoreNumber => write(at, x.c, x.size);
                AddNumber => write(at, wrap(memory.littleIntAt(at, x.size) + x.c), x.size);
                CountDown => {
                    write(at, wrap(memory.littleIntAt(at, x.size) - 1), x.size);
                    if (memory.littleIntAt(at, x.size) == 0) { i = labels[x.c]; }
                }
                Address => ints[x.to] = at;
                Function => ints[x.to] = CODE + x.n;
                Call, CallAt => {
                    let ws: int[] = []; let rs: double[] = [];
                    for (let v in r.lists[x.c]) { if (r.reals[v]) { rs.push(reals[v]); } else { ws.push(ints[v]); } }
                    let other = all[if (x.step is Call) x.n else a - CODE];
                    run(other, ws, rs);
                    if (x.to >= 0) { if (returnsReal(other.id)) { reals[x.to] = realResult; } else { ints[x.to] = wholeResult; } }
                }
                Exchange => {
                    ints[x.to] = memory.littleIntAt(a + x.n, 4);
                    write(a + x.n, ints[x.c], 4);
                }
                Order => {}
                AddTogether => write(a + x.n, wrap(memory.littleIntAt(a + x.n, 8) + ints[x.c]), 8);
                MoveBytes => { for (let k in 0..<ints[x.c]) { memory[a + k] = memory[b + k]; } }
                FillBytes => { for (let k in 0..<ints[x.c]) { memory[a + k] = b & 255; } }
                Stop => { if (r.code[i - 2].step is Call) { throw Overflow { }; } else { throw Broken { }; } }
                Jump => i = labels[x.n];
                Branch => { if (compare(x.test, a, b)) { i = labels[x.c]; } }
                BranchReal => { if (compareReal(x.test, p, q) != (x.n == 1)) { i = labels[x.c]; } }
                SetIf => ints[x.to] = if (compare(x.test, a, b)) 1 else 0;
                SetIfReal => ints[x.to] = if (compareReal(x.test, p, q)) 1 else 0;
                Return => {
                    if (r.reals[x.a]) { realResult = p; } else { wholeResult = a; }
                    while (memory.length > frame) { memory.pop(); }
                    return;
                }
                else => throw Broken { };
            }
        }
    }

    method write(at: int, value: int, size: int) { for (let k in 0..<size) { memory[at + k] = value >> 8 * k & 255; } }
}

// --- Un programme ---

struct Trial {
    routines: Routine[];
    calls: int[][];                 // ce que le programme donne à chaque fonction : le rang d'un nombre dans ODD
}

method(Trial) invent(size: int, isArm: bool) {
    let all: Routine[] = [];
    for (let id in 0..<FUNCTIONS) {
        let r = Routine { name: "f${id}", id: id, hasOwner: isArm };
        if (id == FUNCTIONS - 1) { for (let _ in 1..4) { r.params.push(r.register()); } }       // celle qui arrête le programme : voir added
        else { for (let k in 1..random(1..11)) { r.params.push(r.register(random(1..3) == 1 && !(k == 1 && isLent(id)))); } }
        all.push(r);
    }
    for (let r in all) { Writer { all: all, r: r, size: size, isReader: onlyReads(r.id), isPlainLoop: random(1..2) == 1 }.run(); }
    let calls: int[][] = [];
    for (let r in all) { calls.push(r.params.map(_ => random(0..<ODD.length))); }
    return Trial { routines: all, calls: calls };
}

// Les nombres attendus : le résultat de chaque fonction, puis les données.
method(int[]) expected(t: Trial) {
    let run = Interpreter { all: t.routines };
    run.memory.pushAll([0; BLOCK_SIZE * POINTERS]);
    for (let part in 1..BLOCKS) { run.write((POINTERS - 1) * BLOCK_SIZE + part * 8, (part - 1) * BLOCK_SIZE, 8); }
    for (let h in HEADS) { run.memory[(h - 1) * BLOCK_SIZE] = 8; }
    let results: int[] = [];
    for (let r in t.routines) {
        let wholes: int[] = []; let reals: double[] = [];
        for (let k, p in r.params) { if (r.reals[p]) { reals.push(double(t.calls[r.id][k])); } else { wholes.push(if (k == 0 && isLent(r.id)) 0 else ODD[t.calls[r.id][k]]); } }
        run.run(r, wholes, reals);
        results.pushLittleInt(if (returnsReal(r.id)) (if (run.realResult >= -1e18 && run.realResult <= 1e18) int(run.realResult) else 1 << 63)
            else run.wholeResult, 8);
    }
    for (let part in 1..BLOCKS) { if (part != RESULTS) { results.pushAll(run.memory.slice((part - 1) * BLOCK_SIZE, part * BLOCK_SIZE)); } }
    return results;
}

// L'exécutable, qui écrit ces nombres. `isFast` : ses fonctions sont d'abord améliorées, ce qui les change.
method(int[]) translate(t: Trial, isFast: bool, isArm: bool) {
    let start = Routine { name: "départ", id: FUNCTIONS, hasOwner: isArm };
    let blocks = [DataBlock { bytes: [0; 16], isLocal: true }, DataBlock { empty: BLOCK_SIZE }, DataBlock { empty: BLOCK_SIZE, isLocal: true },
        DataBlock { empty: FUNCTIONS * 8 }];
    for (let part in RESULTS + 1..POINTERS) { blocks.push(DataBlock { empty: BLOCK_SIZE, isLocal: part == OBJECTS[1] }); }
    for (let part in 1..BLOCKS) { start.store(Spot { base: blockBase(POINTERS), offset: part * 8 }, start.address(Spot { base: blockBase(part) })); }
    for (let h in HEADS) { start.storeNumber(Spot { base: blockBase(h) }, 8, 8); }
    for (let r in t.routines) {
        let args: int[] = [];
        for (let k, p in r.params) {
            let n = t.calls[r.id][k];
            args.push(if (r.reals[p]) start.real(double(n), 8) else if (k == 0 && isLent(r.id)) start.address(Spot { base: blockBase(1) }) else start.number(ODD[n]));
        }
        let to = start.register(returnsReal(r.id));
        start.call(to, r.id, args);
        var value = to;
        if (returnsReal(r.id)) {
            value = start.copyOf(start.number(1 << 63));
            let end = start.label();
            start.branchReal(Test.GreaterEqual, to, start.real(-1e18, 8), end, 8, true);
            start.branchReal(Test.LessEqual, to, start.real(1e18, 8), end, 8, true);
            start.copy(value, start.wholeOf(to, 8));
            start.place(end);
        }
        start.store(Spot { base: blockBase(RESULTS), offset: r.id * 8 }, value);
    }
    for (let part in [RESULTS, 1, 2, 4, 5, 6, 7, 8, 9]) {
        start.emit(Ins {
            step: Step.System, to: NONE,
            c: start.list([start.number(if (isArm) 64 else 1), start.number(1), start.address(Spot { base: blockBase(part) }),
                start.number(if (part == RESULTS) FUNCTIONS * 8 else BLOCK_SIZE)])
        });
    }
    start.emit(Ins { step: Step.System, to: NONE, c: start.list([start.number(if (isArm) 93 else 60), start.number(0)]) });
    start.stop();
    let x64 = X64 { };
    let arm = Arm64 { hasOwner: true, isFar: isArm && random(1..4) == 1 };
    let m: Machine = if (isArm) arm else x64;
    blocks.push(DataBlock { isFixed: true, align: 16 });
    let reals = RealNumbers { block: blocks.last(), number: blocks.length - 1 };
    let starts: int[] = [];
    // Une partie de chaque fonction, tirée au hasard, passe pour rarement utile : elle est traduite autrement, avec le même résultat.
    for (let r in t.routines) {
        let ends: int[] = [r.code.length];
        for (let i, x in r.code) { if (x.step is Jump or Return or Stop) { ends.push(i + 1); } }
        if (random(1..2) == 1) { r.coldAt = ends.pick(); }
    }
    let all: Routine?[] = [];
    for (let r in t.routines + [start]) { all.push(r); }
    if (isFast) {
        let better = Optimizer { routines: all };
        better.run();
        for (let r in all) { better.openLoops(r!); }
        Ranger { routines: all, isOpen: [false; all.length] }.run();
        for (let r in all) { better.finish(r!); }
    }
    for (let r in t.routines + [start]) {
        starts.push(m.code.length);
        let al = Allocator { r: r, cpu: if (isArm) arm64Cpu() else x64Cpu() };
        al.run();
        if (isArm) { Arm64Selector { machine: m, m: arm, r: r, al: al, cpu: al.cpu, blocks: blocks, reals: reals }.run(); }
        else { X64Selector { machine: m, m: x64, r: r, al: al, cpu: al.cpu, blocks: blocks, reals: reals }.run(); }
    }
    starts.push(m.code.length);
    m.openLocals(0);
    if (isArm) { arm.call(FUNCTIONS); } else { x64.call(FUNCTIONS); }
    return executable(m, starts, blocks, FUNCTIONS + 1, null, null);
}

method(int) main(args: string[]) {
    let count = if (args.length > 0) args[0].toInt() ?? 200 else 200;
    let seed = if (args.length > 1) args[1].toInt() ?? 1 else 1;
    let size = if (args.length > 2) args[2].toInt() ?? 60 else 60;
    let isArm = host() is LinuxArm || args.length > 3 && args[3] == "arm64";
    let imitator = if (isArm && !(host() is LinuxArm)) getEnv("GALLOP_QEMU") ?? "" else "";
    let folder = createTempFolder()!;
    let exe = "${folder}/essai"; let out = "${folder}/sortie";
    var failures = 0; var skipped = 0; var far = 0; var steps = 0; var bytes = 0;
    for (let i in 0..<count) {
        seedRandom(seed * 1_000_003 + i);
        let t = invent(size, isArm);
        var wanted: int[] = [];
        try { wanted = expected(t); } catch (e: TooLong) { skipped++; continue; } catch (e: Overflow) { far++; continue; }
        for (let isFast in [false, true]) {
        let file = translate(t, isFast, isArm);
        bytes += file.length;
        for (let r in t.routines) { steps += r.code.length; }
        writeBytes(exe, file);
        makeExecutable(exe);
        let code = runProgram("sh", ["-c", "$2 \"$0\" > \"$1\"", exe, out, imitator]);
        let got = readBytes(out) ?? [];
        if (code == 0 && got == wanted) { continue; }
        failures++;
        if (failures > 3) { continue; }
        let all = t.routines.map(r => r.toText());
        var first = 0;
        while (first < min(got.length, wanted.length) && got[first] == wanted[first]) { first++; }
        eprintln("programme ${i} (graine ${seed})${if (isFast) ", amélioré" else ""} : code ${code ?? -1}, ${got.length} octets sur ${wanted.length}, premier écart à ${first} "
            + "(${if (first < FUNCTIONS * 8) "f${first / 8}" else "données"})");
        if (failures == 1) {
            writeBytes("${TRACE}.exe", file);
            writeFile("${TRACE}.txt", all.join("\n"));
            eprintln("  gardé : ${TRACE}.exe et ${TRACE}.txt");
        }
        }
    }
    println("${count - skipped - far} programmes, ${steps} instructions simples, ${bytes} octets ; ${skipped} trop longs, ${far} arrêtés ; ${failures} faux");
    return if (failures > 0) 1 else 0;
}

let TRACE = "build/machine";
