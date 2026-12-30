// Le programme sous forme d'instructions simples, entre l'arbre typé et le code machine.
//
// Chaque méthode devient une suite d'instructions sur des registres imaginaires, aussi nombreux que l'on veut : m_registers.gp
// leur donne ensuite de vrais registres, puis m_select.gp les traduit. Rien ici ne dépend du processeur.
//
// Un registre contient un nombre, une adresse, ou un nombre à virgule. Ce qui est plus grand (struct, tableau de taille fixe,
// int?) reste en mémoire, dans un emplacement de la méthode, et le registre en contient l'adresse.

import carried;
import m_machine;

enum Step {
    Nothing,
    Number,                 // to = n
    Real,                   // to = le nombre à virgule dont les bits sont n ; size : 4 ou 8
    Copy,                   // to = a
    Add, Subtract, Multiply, And, Or, Xor, ShiftLeft, ShiftRight, ShiftZero,    // to = a, b ; b vaut NONE : le nombre n
    Divide, Modulo,         // de même, une fois écartés 0 et -1
    DivideWhole, ModuloWhole,   // de même, sans signe
    MultiplyHigh,           // les 64 bits du haut de a × b, sans signe
    MultiplySigned,         // les 64 bits du haut de a × n, avec leur signe
    Negate, Invert,         // to = -a, ~a
    LowestBit, HighestBit,  // le rang du premier et du dernier bit à 1 de a, qui n'est pas nul
    RealAdd, RealSubtract, RealMultiply, RealDivide,    // size : 4 ou 8
    RealNegate, RealAbsolute, SquareRoot,
    ToReal,                 // d'un entier à un nombre à virgule de `size` octets
    ToWhole,                // l'inverse, sans la virgule ; hors limites, le plus petit entier
    Resize,                 // d'un nombre à virgule de `size` octets à l'autre taille
    BitsToReal, RealToBits, // les mêmes bits, vus autrement
    // Deux nombres à la fois, entiers ou à virgule, dans un registre fait pour ces derniers. Les calculs, `Load` et `Store` le font aussi avec un
    // `size` de 16. Voir m_pairs.gp.
    Pair,                   // to = a, puis b
    Half,                   // to = le premier nombre de a, ou le second si n vaut 1 ; un entier
    PairAdd, PairSubtract, PairAnd, PairOr, PairXor,
    PairLeft, PairRight,    // de n bits, sans signe
    // De même, mais seize octets à la fois : pour chercher dans un texte.
    PairSame,               // to = 255 là où les deux octets sont les mêmes, 0 ailleurs
    FoundBits,              // to = un bit par octet de a qui vaut 255 : le bit k pour l'octet k ; sur ARM64, le bit 4 × k
    Load,                   // to = la mémoire à a + b × scale + n, sur `size` octets ; négatif : avec son signe
    Store,                  // la mémoire à a + b × scale + n = c, sur `size` octets
    StoreNumber,            // de même, avec le nombre c
    AddNumber,              // ajoute le nombre c à la mémoire
    Exchange,               // to = la mémoire à a + n, qui devient c, sur 4 octets ; aucune autre tâche ne passe entre les deux
    AddTogether,            // ajoute c aux 8 octets rangés à a + n, même si d'autres tâches le font en même temps
    Order,                  // les autres processeurs voient ce qui a été écrit avant, puis ce qui l'est après ; de même pour ce qu'on lit
    CountDown,              // enlève 1 au nombre rangé à a + n, et va à l'étiquette c s'il vaut alors 0
    Address,                // to = a + b × scale + n
    Function,               // to = l'adresse de la fonction n
    Call,                   // to = la fonction n, avec les arguments c ; size : l'endroit du programme, ou 0 : voir m_circles.gp
    CallAt,                 // to = la fonction dont a est l'adresse, avec les arguments c
    CallC,                  // de même pour une fonction du C ; les `scale` derniers arguments vont sur la pile ; n : l'emplacement où
                            // ranger rax, rdx, xmm0 et xmm1, plus 1, ou 0
    System,                 // to = un appel du système, avec les arguments c
    MoveBytes, FillBytes,   // copie, ou remplit avec l'octet b, les c octets à partir de a
    Label,                  // l'étiquette n
    Jump,                   // va à l'étiquette n
    Branch,                 // va à l'étiquette c si a, test, b (ou n)
    BranchReal,             // de même entre nombres à virgule ; n vaut 1 : si la comparaison est fausse, comme avec nan
    SetIf, SetIfReal,       // to = 1 si a, test, b ; sinon 0
    Return,                 // renvoie a, ou rien ; ou, si n n'est pas nul, ce que contient l'emplacement n - 1, rangé comme pour CallC
    Stop,                   // n'arrive jamais ici
    Mark,                   // ne fait rien : un repère pour gdb, de la sorte c ; a : le registre ou l'emplacement d'une variable
}

// Les comparaisons. De Below à Above, elles ne regardent pas le signe. Les six dernières demandent si a + b, a - b ou a × b dépasse ce que contient
// un int, ou s'il y tient ; le calcul, à part, vient juste après, et le processeur fait alors les deux à la fois.
enum Test { Equal, NotEqual, Less, GreaterEqual, LessEqual, Greater, Below, AboveEqual, BelowEqual, Above, AddOver, AddFits, SubOver, SubFits, MulOver, MulFits }

method(Test) opposite(t: Test) {
    return match (t) {
        Equal => Test.NotEqual; NotEqual => Test.Equal; Less => Test.GreaterEqual; GreaterEqual => Test.Less;
        LessEqual => Test.Greater; Greater => Test.LessEqual; Below => Test.AboveEqual; AboveEqual => Test.Below;
        BelowEqual => Test.Above; Above => Test.BelowEqual;
        AddOver => Test.AddFits; AddFits => Test.AddOver; SubOver => Test.SubFits; SubFits => Test.SubOver; MulOver => Test.MulFits; MulFits => Test.MulOver;
    };
}

// Cette comparaison demande-t-elle si un calcul dépasse ce que contient un int ? Et lequel ?
method(bool) isOver(t: Test) { return t is AddOver or AddFits or SubOver or SubFits or MulOver or MulFits; }
method(Step) stepOf(t: Test) { return match (t) { AddOver, AddFits => Step.Add; SubOver, SubFits => Step.Subtract; else => Step.Multiply; }; }
method(Test) overTest(s: Step) { return match (s) { Add => Test.AddOver; Subtract => Test.SubOver; else => Test.MulOver; }; }

// Ce calcul dépasse-t-il ce que contient un int ? Sans le faire.
method(bool) isTooFar(step: Step, a: int, b: int) {
    let most = 0x7FFFFFFFFFFFFFFF; let least = -most - 1;
    return match (step) {
        Add => if (b > 0) a > most - b else a < least - b;
        Subtract => if (b > 0) a < least + b else a > most + b;
        else => if (a == 0 || b == 0) false else if (a == -1) b == least else if (b == -1) a == least
            else if (b > 0) a > most / b || a < least / b else a < most / b || a > least / b;
    };
}

// Peut-on faire quelques additions avec ce nombre sans jamais dépasser ce que peut tenir un « int » ?
method(bool) isModest(n: int) { return n < 1 << 40 && n > -(1 << 40); }

// La réponse de cette comparaison entre deux nombres connus.
method(bool) isSo(t: Test, a: int, b: int) {
    let c = a ^ 1 << 63; let d = b ^ 1 << 63;       // sans signe
    return match (t) {
        Equal => a == b; NotEqual => a != b; Less => a < b; GreaterEqual => a >= b; LessEqual => a <= b; Greater => a > b;
        Below => c < d; AboveEqual => c >= d; BelowEqual => c <= d; Above => c > d;
        AddOver, SubOver, MulOver => isTooFar(stepOf(t), a, b);
        AddFits, SubFits, MulFits => !isTooFar(stepOf(t), a, b);
    };
}

// L'instruction y fait-elle le calcul dont x demande s'il va trop loin ?
method(bool) isSameWork(x: Ins, y: Ins) {
    if (y.step != stepOf(x.test) || y.scale != 1) { return false; }
    return y.a == x.a && y.b == x.b && (x.b >= 0 || y.n == x.n) || x.b >= 0 && !(y.step is Subtract) && y.a == x.b && y.b == x.a;
}

// La même comparaison, une fois ses deux côtés échangés.
method(Test) swapped(t: Test) {
    return match (t) {
        Less => Test.Greater; Greater => Test.Less; LessEqual => Test.GreaterEqual; GreaterEqual => Test.LessEqual;
        Below => Test.Above; Above => Test.Below; BelowEqual => Test.AboveEqual; AboveEqual => Test.BelowEqual;
        else => t;          // les autres se moquent de l'ordre, sauf SubOver et SubFits : voir branch
    };
}

// Ce que regarde une instruction qui lit ou change la mémoire : ce que change l'une ne touche pas toujours à ce qu'a lu l'autre. Voir m_loops.gp.
enum About {
    Any,                    // on ne sait pas
    Head,                   // le début d'un tableau, d'un dictionnaire ou d'un texte : sa longueur, l'adresse de ses éléments
    Item,                   // un élément d'un tableau ou d'un dictionnaire : un nombre, une struct
    Link,                   // de même, mais c'est l'adresse d'un objet, d'un texte ou d'un autre tableau
    Field,                  // un champ d'un objet ; a est l'adresse de cet objet
    Part,                   // de même, mais a est une adresse à l'intérieur de l'objet
    Count,                  // le nombre de références d'un objet
    Fresh,                  // une autre tâche peut le changer à tout moment : toujours relu
}

// Ce que regarde une adresse à l'intérieur de celle-ci.
method(About) aboutPart(a: About) { return if (a is Field) About.Part else a; }

let NONE = -1;

struct Ins {
    step: Step;
    to: int = NONE;
    a: int = NONE;
    b: int = NONE;
    c: int = NONE;
    n: int = 0;
    size: int = 8;
    scale: int = 1;
    test: Test = Test.Equal;
    about: About = About.Any;
}

// Où commence une adresse : un registre, un emplacement de la méthode, ou un bloc de données. Les deux derniers se notent par
// des nombres négatifs.
private let FIRST_SLOT = -2;
private let FIRST_BLOCK = -1_000_000_000;

method(int) slotBase(slot: int) { return FIRST_SLOT - slot; }
method(int) blockBase(block: int) { return FIRST_BLOCK - block; }
method(bool) isSlot(base: int) { return base <= FIRST_SLOT && base > FIRST_BLOCK; }
method(bool) isBlock(base: int) { return base <= FIRST_BLOCK; }
method(int) slotOf(base: int) { return FIRST_SLOT - base; }
method(int) blockOf(base: int) { return FIRST_BLOCK - base; }

// Le bloc de données dont se sert cette instruction, ou NONE.
method(int) blockIn(x: Ins) { return if (isBlock(x.a)) blockOf(x.a) else NONE; }

// Un endroit de la mémoire.
struct Spot {
    base: int;
    index: int = NONE;
    scale: int = 1;
    offset: int = 0;
    about: About = About.Any;

    method(Spot) plus(more: int) { return this with { offset: offset + more }; }
}

// Une fonction en cours d'écriture.
class Routine {
    let name: string;
    let id: int;
    let isWindows: bool = false;    // pour appeler une fonction du système : voir CallC
    let hasOwner: bool = false;     // OWNER donne ce qui appartient à la tâche en cours
    var isFromC: bool = false;      // c'est peut-être le C qui l'appelle, et ce registre ne contient alors plus rien de tel
    let params: int[] = [];         // les registres imaginaires qui les reçoivent
    var isAsked: bool = false;      // le premier est l'adresse où ranger une grande struct, que le C donne dans un registre à part
    var stacked: int = 0;           // les derniers, que le C donne sur la pile même s'il reste des registres
    var code: Ins[] = [];
    var coldAt: int = 0x7FFFFFFFFFFF;   // où commence, dans `code`, ce qui était à l'écart
    var entry: int = 0;             // avant cette instruction, la fonction peut finir sans rien avoir préparé
    private let aways: Ins[][] = []; // ce qui ne sert presque jamais, écrit après tout le reste
    let lists: int[][] = [];        // les arguments des appels
    let reals: bool[] = [];         // ce registre contient un nombre à virgule
    let numbers: int?[] = [];       // le nombre que contient un registre, s'il ne change jamais
    let slots: int[] = [];          // la taille de chaque emplacement
    let depths: int[] = [];         // pour chaque étiquette : le nombre de boucles autour
    var depth: int = 0;
    var isLeft: bool = false;       // la suite n'est jamais atteinte
    // Avec --debug : voir m_debug.gp.
    let isDebug: bool = false;
    var file: int = NONE;           // le fichier et la ligne de cette méthode du programme, et la ligne que l'on traduit
    var row: int = 0;
    var line: int = 0;
    var column: int = 0;            // celle où commence l'instruction que l'on traduit
    var shownResult: int = NONE;
    let pinned: int[] = [];         // les registres des variables, qui restent en mémoire

    method(int) register(isReal: bool) {
        reals.push(isReal);
        numbers.push(null);
        return reals.length - 1;
    }
    method(int) register() { return register(false); }

    method(int) slot(size: int) { slots.push(size); return slots.length - 1; }

    method(int) label() { depths.push(depth); return depths.length - 1; }

    method mark(kind: int, n: int, a: int) {
        if (!isDebug || file == NONE && kind is MARK_LINE or MARK_ASIDE or MARK_SHOWN) { return; }
        if (a >= 0) { pinned.push(a); }
        code.push(Ins { step: Step.Mark, a: a, c: kind, n: n, size: column });
    }

    // Les variables que déclare `action` n'existent que là.
    method inside(action: () => void) {
        mark(MARK_OPEN, 0, NONE);
        action();
        mark(MARK_CLOSE, 0, NONE);
    }

    method emit(i: Ins) {
        if (isLeft && !(i.step is Label)) { return; }
        isLeft = i.step is Jump or Return or Stop;
        code.push(i);
    }

    // --- Nombres ---

    method(int) number(n: int) {
        let to = register();
        numbers[to] = n;
        emit(Ins { step: Step.Number, to: to, n: n });
        return to;
    }
    method(int) real(value: double, size: int) {
        let to = register(true);
        let bits: int[] = [];
        bits.pushLittleDouble(value, size);
        emit(Ins { step: Step.Real, to: to, n: bits.littleIntAt(0, size), size: size });
        return to;
    }

    // Le nombre que contient ce registre, s'il tient dans une instruction.
    method(int?) small(r: int) {
        let n = if (r >= 0) numbers[r] else null;
        return if (n != null && n >= -0x80000000 && n <= 0x7FFFFFFF) n else null;
    }

    method copy(to: int, from: int) { if (to != from) { emit(Ins { step: Step.Copy, to: to, a: from }); } }
    method(int) copyOf(from: int) {
        let to = register(reals[from]);
        emit(Ins { step: Step.Copy, to: to, a: from });
        return to;
    }

    method(int) apply(step: Step, a: int, b: int) {
        let to = register();
        applyTo(to, step, a, b);
        return to;
    }

    method applyTo(to: int, step: Step, a: int, b: int) {
        let n = small(b);
        if (n != null && !(step is MultiplyHigh)) { emit(Ins { step: step, to: to, a: a, n: n }); return; }
        let isEither = step is Add or Multiply or And or Or or Xor;
        let first = if (isEither) small(a) else null;
        if (first != null) { emit(Ins { step: step, to: to, a: b, n: first }); return; }
        emit(Ins { step: step, to: to, a: a, b: b });
    }
    method(int) applyNumber(step: Step, a: int, n: int) {
        let to = register();
        emit(Ins { step: step, to: to, a: a, n: n });
        return to;
    }

    method(int) alone(step: Step, a: int) {
        let to = register();
        emit(Ins { step: step, to: to, a: a });
        return to;
    }

    method(int) applyReal(step: Step, a: int, b: int, size: int) {
        let to = register(true);
        emit(Ins { step: step, to: to, a: a, b: b, size: size });
        return to;
    }
    method(int) aloneReal(step: Step, a: int, size: int) { return applyReal(step, a, NONE, size); }
    method(int) wholeOf(a: int, size: int) {
        let to = register();
        emit(Ins { step: Step.ToWhole, to: to, a: a, size: size });
        return to;
    }

    // --- Mémoire ---

    method(int) load(from: Spot, size: int, isReal: bool) {
        let to = register(isReal);
        loadTo(to, from, size);
        return to;
    }
    method(int) load(from: Spot, size: int) { return load(from, size, false); }
    method(int) load(from: Spot) { return load(from, 8, false); }
    method loadTo(to: int, from: Spot, size: int) {
        emit(Ins { step: Step.Load, to: to, a: from.base, b: from.index, scale: from.scale, n: from.offset, size: size, about: from.about });
    }

    method store(to: Spot, value: int, size: int) {
        let n = small(value);
        if (n != null) { storeNumber(to, n, size); return; }
        emit(Ins { step: Step.Store, a: to.base, b: to.index, scale: to.scale, n: to.offset, c: value, size: size, about: to.about });
    }
    method store(to: Spot, value: int) { store(to, value, 8); }
    method storeNumber(to: Spot, n: int, size: int) {
        emit(Ins { step: Step.StoreNumber, a: to.base, b: to.index, scale: to.scale, n: to.offset, c: n, size: size, about: to.about });
    }
    method addNumber(to: Spot, n: int, size: int) {
        emit(Ins { step: Step.AddNumber, a: to.base, b: to.index, scale: to.scale, n: to.offset, c: n, size: size, about: to.about });
    }

    method(int) address(of: Spot) {
        if (of.base >= 0 && of.index == NONE && of.offset == 0) { return of.base; }
        let to = register();
        emit(Ins { step: Step.Address, to: to, a: of.base, b: of.index, scale: of.scale, n: of.offset });
        return to;
    }

    // L'adresse de cette fonction.
    method(int) function(number: int) {
        let to = register();
        emit(Ins { step: Step.Function, to: to, n: number });
        return to;
    }

    // --- Appels ---

    method(int) list(args: int[]) { lists.push(args); return lists.length - 1; }

    method call(to: int, function: int, args: int[]) { call(to, function, args, 0); }
    method call(to: int, function: int, args: int[], site: int) { emit(Ins { step: Step.Call, to: to, n: function, c: list(args), size: site }); }
    method callAt(to: int, code: int, args: int[]) { emit(Ins { step: Step.CallAt, to: to, a: code, c: list(args) }); }

    // Une fonction du C. `stacked` : ce qu'elle attend sur la pile. `results` : un emplacement pour tous les registres où elle rend une struct, ou
    // NONE. `asked` : là où elle doit en ranger une grande, si un registre à part le dit ; ou NONE.
    method callC(to: int, code: int, args: int[], stacked: int[], results: int, asked: int) {
        emit(Ins { step: Step.CallC, to: to, a: code, b: asked, c: list(args + stacked), scale: stacked.length, n: results + 1 });
    }

    // --- Sauts ---

    method place(label: int) {
        depths[label] = depth;
        emit(Ins { step: Step.Label, n: label });
    }
    method jump(label: int) { emit(Ins { step: Step.Jump, n: label }); }

    method branch(test: Test, a: int, b: int, label: int) {
        let n = small(b);
        if (n != null) { branchNumber(test, a, n, label); return; }
        let first = if (test is SubOver or SubFits) null else small(a);
        if (first != null) { branchNumber(swapped(test), b, first, label); return; }
        emit(Ins { step: Step.Branch, test: test, a: a, b: b, c: label });
    }
    method branchNumber(test: Test, a: int, n: int, label: int) {
        emit(Ins { step: Step.Branch, test: test, a: a, n: n, c: label });
    }
    method branchReal(test: Test, a: int, b: int, label: int, size: int, isNot: bool) {
        emit(Ins { step: Step.BranchReal, test: test, a: a, b: b, c: label, size: size, n: if (isNot) 1 else 0 });
    }

    method(int) setIf(test: Test, a: int, b: int) {
        let to = register();
        let n = small(b);
        if (n != null) { emit(Ins { step: Step.SetIf, test: test, to: to, a: a, n: n }); return to; }
        let first = small(a);
        if (first != null) { emit(Ins { step: Step.SetIf, test: swapped(test), to: to, a: b, n: first }); return to; }
        emit(Ins { step: Step.SetIf, test: test, to: to, a: a, b: b });
        return to;
    }
    method(int) setIfReal(test: Test, a: int, b: int, size: int) {
        let to = register();
        emit(Ins { step: Step.SetIfReal, test: test, to: to, a: a, b: b, size: size });
        return to;
    }

    method leave(value: int) { emit(Ins { step: Step.Return, a: value }); }
    method leaveBlock(slot: int) { emit(Ins { step: Step.Return, n: slot + 1 }); }
    method stop() { emit(Ins { step: Step.Stop }); }

    method countDown(at: Spot, size: int, label: int) {
        emit(Ins { step: Step.CountDown, a: at.base, n: at.offset, size: size, c: label, about: at.about });
    }

    // Écrit à l'écart ce que fait `action`, à partir de cette étiquette : une erreur, un objet à détruire.
    method away(label: int, action: () => void) {
        if (file != NONE) {         // gdb y montre les variables du bloc où il se trouve : l'écart est donc écrit ici même
            let after = this.label();
            jump(after);
            place(label);
            mark(MARK_ASIDE, line, NONE);
            action();
            place(after);
            return;
        }
        let outer = code;
        let wasLeft = isLeft;
        let around = depth;
        code = [];
        isLeft = false;
        depth = -1;
        place(label);
        mark(MARK_ASIDE, line, NONE);
        action();
        aways.push(code);
        code = outer;
        isLeft = wasLeft;
        depth = around;
    }

    // Tout est écrit : ce qui était à l'écart prend sa place, à la fin.
    method finish() {
        if (!isLeft) { stop(); }
        coldAt = code.length;
        for (let part in aways) { code.pushAll(part); }
        aways.clear();
    }

    method setCode(main: Ins[], cold: Ins[]) {
        coldAt = main.length;
        main.pushAll(cold);
        code = main;
    }

    // Pour comprendre un programme mal traduit : ses instructions, une par ligne.
    method(string) toText() {
        let lines = ["${name}(${params.map(p => "r${p}").join(", ")})"];
        let place = (base: int) => if (isBlock(base)) "données ${blockOf(base)}" else if (isSlot(base)) "place ${slotOf(base)}" else "r${base}";
        for (let i, x in code) {
            if (x.step is Label) { lines.push("${x.n}:"); continue; }
            var t = "  ${i.alignRight(4)}  ${x.step}";
            if (x.to != NONE) { t += " r${x.to} ="; }
            if (x.a != NONE) { t += " " + place(x.a); }
            if (x.b != NONE) { t += " r${x.b} × ${x.scale}"; }
            t += " n ${x.n} ${x.size}";
            if (x.step is Branch or SetIf or BranchReal or SetIfReal) { t += " ${x.test}"; }
            if (x.step is Call or CallAt or CallC or System) { t += " (${lists[x.c].map(r => "r${r}").join(", ")})"; }
            else if (x.c != NONE) { t += " c ${x.c}"; }
            if (!(x.about is Any)) { t += " ${x.about}"; }
            lines.push(t);
        }
        return lines.join("\n") + "\n";
    }
}

// Un bloc de données : un texte écrit dans le programme, la description d'un type, un champ « static ».
class DataBlock {
    let bytes: int[] = [];
    let links: Link[] = [];             // les adresses qu'il contient
    let carried: Carried? = null;       // sinon, le contenu de ce fichier, que l'on n'ajoute qu'à la fin de l'exécutable : voir carried.gp
    let isFixed: bool = false;          // ne change jamais : à part, dans une mémoire où l'on ne peut pas écrire
    let isConstant: bool = false;       // ne change jamais non plus : un « let » du programme, dont toutes les valeurs sont ici
    let isLocal: bool = false;          // chaque tâche a le sien : voir m_elf.gp
    let align: int = 8;
    var empty: int = 0;                 // sinon, sa taille, tout étant à zéro
    var place: int = 0;                 // son adresse, une fois le programme rangé

    // Le nombre que l'on y lit, sur `size` octets ; négatif : avec son signe. null si l'on ne peut pas le savoir d'avance.
    method(int?) numberAt(at: int, size: int) {
        let count = abs(size);
        if (!isConstant || count > 8 || at < 0 || at + count > max(bytes.length, empty)) { return null; }
        if (bytes.length == 0) { return 0; }
        if (links.any(l => l.at < at + count && at < l.at + 8)) { return null; }
        let n = bytes.littleIntAt(at, count);
        return if (size < 0) n << 64 - 8 * count >> 64 - 8 * count else n;
    }
}

// Les nombres à virgule écrits dans le programme : une instruction les lit dans ce bloc, sans passer par un registre.
class RealNumbers {
    let block: DataBlock;
    let number: int;                    // ce bloc, parmi tous
    private let places: int[int] = [];
    private let twins: int[int] = [];

    // Où est le nombre dont voici les bits.
    method(int) placeOf(bits: int) {
        if (let at = places[bits]) { return at; }
        places[bits] = block.bytes.length;
        block.bytes.pushLittleInt(bits, 8);
        return places[bits]!;
    }
    // De même, écrit deux fois de suite à un multiple de 16, comme le demandent les instructions qui changent des bits.
    method(int) twinOf(bits: int) {
        if (let at = twins[bits]) { return at; }
        if (block.bytes.length % 16 != 0) { block.bytes.pushLittleInt(0, 8); }
        twins[bits] = block.bytes.length;
        for (let _ in 1..2) { block.bytes.pushLittleInt(bits, 8); }
        return twins[bits]!;
    }
}

struct Link {
    at: int;
    base: int = NONE;                   // un autre bloc, à partir de son octet `offset`
    offset: int = 0;
    function: int = NONE;               // ou une fonction
    code: int = NONE;                   // ou un endroit du code
}
