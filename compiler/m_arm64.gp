// Les instructions d'un processeur ARM64, comme celui d'un Raspberry Pi. Chacune tient sur quatre octets.
//
// Une instruction ne contient qu'un petit nombre, et ne calcule jamais dans la mémoire : ce qui en demanderait trop passe par TEMP, un registre
// que personne d'autre n'utilise.
import m_machine;

let SP = 31;                            // le haut de la pile, ou, selon l'instruction,
let ZERO = 31;                          // un registre qui vaut toujours 0
let LINK = 30;                          // l'adresse où revenir après un appel
let FRAME = 29;
let ARM_OWNER = 28;                     // dans un programme qui lance des tâches : le début de ce qui appartient à celle en cours
let TEMP = 15;
let VALUE = 14;                         // un autre, pour m_select_arm64.gp
let OWNER_PLACE = 16;                   // où la bibliothèque du C garde pour chaque fil, après son repère, l'adresse que contient ARM_OWNER

method(Cpu) arm64Cpu() {
    return Cpu {
        split: 32,
        wholes: [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 19, 20, 21, 22, 23, 24, 25, 26, 27, 28],
        // Une fonction du C veut retrouver la moitié de v8 à v15 comme elle l'a laissée : ils ne sont donnés à personne.
        reals: [0, 1, 2, 3, 4, 5, 6, 7, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27, 28, 29],
        kept: [19, 20, 21, 22, 23, 24, 25, 26, 27, 28],
        given: [0, 1, 2, 3, 4, 5, 6, 7],
        asked: 8,
        system: [8, 0, 1, 2, 3, 4, 5],
        spare: 16,
        other: 17,
        realSpare: 31,
        stack: SP,
        frame: FRAME,
        returnRoom: 0,
        byDivision: [],
        byShift: [],
        byCopy: [],
        bySystem: [0, 1, 2, 3, 4, 5, 8]
    };
}

// Hole.kind : ce qu'il manque à une instruction.
private let PAGE = 1;                   // la distance jusqu'aux 4096 octets où est l'adresse
private let LOW = 2;                    // les 12 bits du bas
private let LOW_UNIT = 3;               // de même, comptés en 1, 2, 4 ou 8 octets : 3, 4, 5 ou 6
private let HIGH = 7;                   // les 12 bits du dessus
private let LINKED = 8;                 // un appel : la distance, en instructions

// Les conditions que vérifie un saut.
let EQ = 0; let NE = 1; let HS = 2; let LO = 3; let MI = 4; let PL = 5; let VS = 6; let VC = 7; let HI = 8; let LS = 9; let GE = 10; let LT = 11;
let GT = 12; let LE = 13;

// Un saut trop court pour aller là : la fonction s'écrit alors une seconde fois, avec des sauts plus longs.
exception TooFar { }

// Le nombre n, tel que l'attendent « and », « or » et « xor » : une suite de 1, décalée en rond, et répétée ; -1 s'il n'a pas cette forme.
method(int) patternOf(n: int) {
    if (n is 0 or -1) { return -1; }
    var size = 64;
    while (size > 2) {
        let half = size / 2;
        let mask = (1 << half) - 1;
        if ((n & mask) != (n >>> half & mask)) { break; }
        size = half;
    }
    let all = if (size == 64) -1 else (1 << size) - 1;
    let part = n & all;
    let isSplit = (part & 1) == 1;              // la suite passe par le bout et revient au début : on regarde alors ses 0
    let run = if (isSplit) ~part & all else part;
    let first = run.lowestBit()!;
    let rest = run >>> first;
    if ((rest & wrap(rest + 1)) != 0) { return -1; }
    let length = if (rest == -1) 64 else wrap(rest + 1).lowestBit()!;
    let ones = if (isSplit) size - length else length;
    let turn = if (isSplit) size - first - length else (size - first) % size;
    return (if (size == 64) 1 else 0) << 12 | turn << 6 | (~(size * 2 - 1) | ones - 1) & 0x3F;
}

// Le nombre à virgule dont voici les bits, tel que l'attend une instruction qui le contient ; -1 s'il n'y entre pas.
method(int) shortReal(bits: int, size: int) {
    if (size == 4) {
        return if ((bits & 0x7FFFF) == 0 && (bits >> 25 & 0x3F) is 0x20 or 0x1F) (bits >> 31 & 1) << 7 | bits >> 19 & 0x7F else -1;
    }
    return if ((bits & 0xFFFFFFFFFFFF) == 0 && (bits >> 54 & 0x1FF) is 0x100 or 0xFF) (bits >> 63 & 1) << 7 | bits >> 48 & 0x7F else -1;
}

class Arm64 extends Machine {
    var isFar: bool = false;            // chaque saut qui dépend de quelque chose passe par un autre, qui va plus loin
    var hasSlot: bool = false;          // avec des tâches et la bibliothèque du C : voir OWNER_PLACE
    // La fonction en cours.
    private var labels: int[] = [];     // l'endroit de chaque étiquette
    private var jumps: Hole[] = [];

    method word(n: int) { four(n); }

    override method pad() { while (code.length % 16 != 0) { word(0); } }

    override method(int) filled(h: Hole, old: int, address: int, here: int) {
        return old | match (h.kind) {
            PAGE => { let pages = (address >> 12) - (here >> 12); give (pages & 3) << 29 | (pages >> 2 & 0x7FFFF) << 5; }
            LOW => (address & 0xFFF) << 10;
            HIGH => (address >> 12 & 0xFFF) << 10;
            LINKED => address - here >> 2 & 0x3FFFFFF;
            else => (address & 0xFFF) >> h.kind - LOW_UNIT << 10;
        };
    }
    private method hole(m: Memory, kind: int) {
        holes.push(Hole { at: code.length, block: m.block, offset: m.offset, isLocal: m.isLocal, kind: kind });
    }

    // --- Nombres ---

    override method move(to: int, from: int) {
        if (to == from) { return; }
        if (to == SP || from == SP) { word(0x91000000 | from << 5 | to); } else { word(0xAA0003E0 | from << 16 | to); }
    }

    override method set(to: int, n: int) {
        var zeros = 0; var ones = 0;
        for (let i in 0..3) {
            let part = n >> i * 16 & 0xFFFF;
            if (part == 0) { zeros++; } else if (part == 0xFFFF) { ones++; }
        }
        let isBack = ones > zeros;              // partir de 64 bits à 1 plutôt qu'à 0
        if (max(ones, zeros) < 3) {
            let pattern = patternOf(n);
            if (pattern >= 0) { word(0xB2000000 | pattern << 10 | ZERO << 5 | to); return; }
        }
        let empty = if (isBack) 0xFFFF else 0;
        var isFirst = true;
        for (let i in 0..3) {
            let part = n >> i * 16 & 0xFFFF;
            if (part == empty) { continue; }
            if (isFirst) { word((if (isBack) 0x92800000 else 0xD2800000) | i << 21 | (part ^ empty) << 5 | to); }
            else { word(0xF2800000 | i << 21 | part << 5 | to); }
            isFirst = false;
        }
        if (isFirst) { word((if (isBack) 0x92800000 else 0xD2800000) | to); }
    }

    // --- Mémoire ---

    // Cette distance s'écrit-elle dans l'instruction elle-même ? `unit` : le nombre d'octets lus, en puissance de 2.
    private method(bool) isNear(offset: int, unit: int) {
        return offset >= -256 && offset < 256 || offset >= 0 && offset < 4096 << unit && (offset & (1 << unit) - 1) == 0;
    }

    private method(int) rankOf(scale: int) { return if (scale == 8) 3 else if (scale == 4) 2 else if (scale == 2) 1 else 0; }

    // Le début d'une adresse dans un bloc : à la place des 12 bits du bas, que l'instruction suivante ajoutera.
    private method openBlock(to: int, m: Memory) {
        hole(if (isBefore(m)) m with { offset: 0 } else m, if (m.isLocal) HIGH else PAGE);
        word(if (m.isLocal) 0x91400000 | ARM_OWNER << 5 | to else 0x90000000 | to);
    }
    private method addLow(to: int, m: Memory) {
        hole(if (isBefore(m)) m with { offset: 0 } else m, LOW);
        word(0x91000000 | to << 5 | to);
        if (isBefore(m)) { addNumber(to, to, m.offset); }
    }
    // Avant ce qui appartient à la tâche, peut-être, avec un indice qui y ramène : ces instructions ne savent qu'avancer.
    private method(bool) isBefore(m: Memory) { return m.isLocal && m.offset < 0; }

    // Lit ou écrit ce registre. `op` : l'instruction, avec une distance comptée en `unit`.
    private method reach(op: int, unit: int, r: int, m: Memory) {
        if (m.block >= 0) {
            openBlock(TEMP, m);
            if (m.index < 0 && unit <= 3 && !isBefore(m) && (m.offset & (1 << unit) - 1) == 0) {
                hole(m, LOW_UNIT + unit);
                word(op | TEMP << 5 | r);
                return;
            }
            addLow(TEMP, m);
            reach(op, unit, r, Memory { base: TEMP, index: m.index, scale: m.scale });
            return;
        }
        if (m.index >= 0) {
            let rank = rankOf(m.scale);
            let isDirect = rank == 0 || rank == unit;
            if (m.offset != 0 && isNear(m.offset, unit)) {
                addScaled(TEMP, m.base, m.index, rank);
                reach(op, unit, r, Memory { base: TEMP, offset: m.offset });
                return;
            }
            var base = m.base;
            if (m.offset != 0) { addNumber(TEMP, base, m.offset); base = TEMP; }
            if (isDirect) { word(op - 0x1000000 + 0x206800 | m.index << 16 | (if (rank > 0) 1 else 0) << 12 | base << 5 | r); return; }
            addScaled(TEMP, base, m.index, rank);
            word(op | TEMP << 5 | r);
            return;
        }
        if (m.offset >= 0 && m.offset < 4096 << unit && (m.offset & (1 << unit) - 1) == 0) { word(op | m.offset >> unit << 10 | m.base << 5 | r); }
        else if (m.offset >= -256 && m.offset < 256) { word(op - 0x1000000 | (m.offset & 0x1FF) << 12 | m.base << 5 | r); }
        else if (m.offset > 0 && m.offset < 0x1000000 && (m.offset & (1 << unit) - 1) == 0) {
            word(0x91400000 | m.offset >> 12 << 10 | m.base << 5 | TEMP);
            word(op | (m.offset & 0xFFF) >> unit << 10 | TEMP << 5 | r);
        } else {
            addNumber(TEMP, m.base, m.offset);
            word(op | TEMP << 5 | r);
        }
    }

    override method load(to: int, m: Memory, size: int) {
        match (size) {
            8 => reach(0xF9400000, 3, to, m);
            4 => reach(0xB9400000, 2, to, m);
            -4 => reach(0xB9800000, 2, to, m);
            2 => reach(0x79400000, 1, to, m);
            -2 => reach(0x79800000, 1, to, m);
            -1 => reach(0x39800000, 0, to, m);
            else => reach(0x39400000, 0, to, m);
        }
    }
    override method store(m: Memory, from: int, size: int) {
        match (size) {
            8 => reach(0xF9000000, 3, from, m);
            4 => reach(0xB9000000, 2, from, m);
            2 => reach(0x79000000, 1, from, m);
            else => reach(0x39000000, 0, from, m);
        }
    }
    override method loadReal(to: int, m: Memory, size: int) {
        match (size) { 4 => reach(0xBD400000, 2, to, m); 16 => reach(0x3DC00000, 4, to, m); else => reach(0xFD400000, 3, to, m); }
    }
    override method storeReal(m: Memory, from: int, size: int) {
        match (size) { 4 => reach(0xBD000000, 2, from, m); 16 => reach(0x3D800000, 4, from, m); else => reach(0xFD000000, 3, from, m); }
    }

    // La même mémoire, que l'on peut lire puis écrire sans calculer deux fois son adresse, ni garder un autre registre que sa base.
    method(Memory) settled(m: Memory, size: int) {
        if (m.block < 0 && m.index < 0 && isNear(m.offset, rankOf(size))) { return m; }
        address(TEMP, m);
        return Memory { base: TEMP };
    }

    method address(to: int, m: Memory) {
        if (m.block >= 0) {
            let first = if (m.index >= 0) TEMP else to;
            openBlock(first, m);
            addLow(first, m);
            if (m.index >= 0) { addScaled(to, TEMP, m.index, rankOf(m.scale)); }
            return;
        }
        if (m.index < 0) { addNumber(to, m.base, m.offset); return; }
        addScaled(to, m.base, m.index, rankOf(m.scale));
        addNumber(to, to, m.offset);
    }
    method function(to: int, number: int) {
        holes.push(Hole { at: code.length, function: number, kind: PAGE });
        word(0x90000000 | to);
        holes.push(Hole { at: code.length, function: number, kind: LOW });
        word(0x91000000 | to << 5 | to);
    }

    // --- Entiers ---

    // to = a, op, b << rank : add 0x8B, sub 0xCB, and 0x8A, or 0xAA, xor 0xCA
    method apply(op: int, to: int, a: int, b: int, rank: int) { word(op << 24 | b << 16 | rank << 10 | a << 5 | to); }
    method apply(op: int, to: int, a: int, b: int) { apply(op, to, a, b, 0); }
    method addScaled(to: int, a: int, b: int, rank: int) {
        if (a == SP) { word(0x8B206000 | b << 16 | rank << 10 | SP << 5 | to); } else { apply(0x8B, to, a, b, rank); }
    }
    method addNumber(to: int, a: int, n: int) {
        if (n == 0) { move(to, a); return; }
        let op = if (n > 0) 0x91000000 else 0xD1000000;
        let size = wrap(abs(n));
        if (size > 0 && size < 0x1000000) {
            var from = a;
            if (size >> 12 > 0) { word(op | 0x400000 | size >> 12 << 10 | from << 5 | to); from = to; }
            if ((size & 0xFFF) > 0) { word(op | (size & 0xFFF) << 10 | from << 5 | to); }
            return;
        }
        let part = if (to == a || to == SP) TEMP else to;
        set(part, n);
        if (to == SP) { word(0x8B206000 | part << 16 | a << 5 | SP); } else { addScaled(to, a, part, 0); }
    }
    // and 0x92, or 0xB2, xor 0xD2
    method applyNumber(op: int, to: int, a: int, n: int) {
        let pattern = patternOf(n);
        if (pattern >= 0) { word(op << 24 | pattern << 10 | a << 5 | to); return; }
        set(TEMP, n);
        apply(op - 8, to, a, TEMP);           // la même, entre deux registres
    }
    method multiply(to: int, a: int, b: int) { word(0x9B007C00 | b << 16 | a << 5 | to); }
    method multiplyLess(to: int, a: int, b: int, from: int) { word(0x9B008000 | b << 16 | from << 10 | a << 5 | to); }       // from - a × b
    method highPart(to: int, a: int, b: int, isSigned: bool) { word((if (isSigned) 0x9B407C00 else 0x9BC07C00) | b << 16 | a << 5 | to); }
    method divide(to: int, a: int, b: int, isSigned: bool) { word((if (isSigned) 0x9AC00C00 else 0x9AC00800) | b << 16 | a << 5 | to); }
    // 0 : vers la gauche ; 1 : vers la droite ; 2 : en gardant le signe
    method shift(kind: int, to: int, a: int, n: int) {
        match (kind) {
            0 => word(0xD3400000 | (64 - n & 63) << 16 | 63 - n << 10 | a << 5 | to);
            1 => word(0xD340FC00 | n << 16 | a << 5 | to);
            else => word(0x9340FC00 | n << 16 | a << 5 | to);
        }
    }
    method shiftBy(kind: int, to: int, a: int, b: int) { word(0x9AC02000 | kind << 10 | b << 16 | a << 5 | to); }
    method negate(to: int, a: int) { apply(0xCB, to, ZERO, a); }
    method invert(to: int, a: int) { word(0xAA2003E0 | a << 16 | to); }
    method countZeros(to: int, a: int) { word(0xDAC01000 | a << 5 | to); }
    method reverseBits(to: int, a: int) { word(0xDAC00000 | a << 5 | to); }

    // De même, en notant si le résultat dépasse ce que contient un registre : voir VS et VC.
    method addSure(isLess: bool, to: int, a: int, b: int) { word((if (isLess) 0xEB000000 else 0xAB000000) | b << 16 | a << 5 | to); }
    method addSureNumber(isLess: bool, to: int, a: int, n: int) {
        let size = wrap(abs(n));
        if (size >= 0 && size < 4096) { word((if ((n >= 0) != isLess) 0xB1000000 else 0xF1000000) | size << 10 | a << 5 | to); return; }
        set(TEMP, n);
        addSure(isLess, to, a, TEMP);
    }
    // Une multiplication tient dans un registre si sa moitié du haut ne fait que répéter le signe de celle du bas.
    method compareHigh(high: int, low: int) { word(0xEB80FC1F | low << 16 | high << 5); }
    method compare(a: int, b: int) { word(0xEB00001F | b << 16 | a << 5); }
    method compareNumber(a: int, n: int) {
        let size = wrap(abs(n));
        let op = if (n >= 0) 0xF100001F else 0xB100001F;
        if (size >= 0 && size < 4096) { word(op | size << 10 | a << 5); return; }
        if (size > 0 && size < 0x1000000 && (size & 0xFFF) == 0) { word(op | 0x400000 | size >> 12 << 10 | a << 5); return; }
        set(TEMP, n);
        compare(a, TEMP);
    }
    method setIf(condition: int, to: int) { word(0x9A9F07E0 | (condition ^ 1) << 12 | to); }
    method select(condition: int, to: int, a: int, b: int) { word(0x9A800000 | b << 16 | condition << 12 | a << 5 | to); }

    // --- À plusieurs : ce que lit ou écrit une autre tâche ---

    method loadFresh(to: int, base: int) { word(0x88DFFC00 | base << 5 | to); }                 // 4 octets, avant tout ce qui suit
    method loadAlone(to: int, base: int, isWide: bool) { word((if (isWide) 0xC85FFC00 else 0x885FFC00) | base << 5 | to); }
    method storeAlone(isRefused: int, from: int, base: int, isWide: bool) { word((if (isWide) 0xC800FC00 else 0x8800FC00) | isRefused << 16 | base << 5 | from); }
    method fence() { word(0xD5033BBF); }                                                        // rien ne passe de l'autre côté

    // --- Nombres à virgule : 4 ou 8 octets, ou deux nombres de 8 octets, 16 ---

    private method(int) sized(op: int, wide: int, size: int) { return if (size == 16) wide else if (size == 4) op - 0x400000 else op; }

    override method moveReal(to: int, from: int) { if (to != from) { word(0x4EA01C00 | from << 16 | from << 5 | to); } }
    method clearReal(to: int) { word(0x6F00E400 | to); }
    method setReal(to: int, short: int, size: int) { word(sized(0x1E601000, 0, size) | short << 13 | to); }
    method addReal(to: int, a: int, b: int, size: int) { word(sized(0x1E602800, 0x4E60D400, size) | b << 16 | a << 5 | to); }
    method subtractReal(to: int, a: int, b: int, size: int) { word(sized(0x1E603800, 0x4EE0D400, size) | b << 16 | a << 5 | to); }
    method multiplyReal(to: int, a: int, b: int, size: int) { word(sized(0x1E600800, 0x6E60DC00, size) | b << 16 | a << 5 | to); }
    method divideReal(to: int, a: int, b: int, size: int) { word(sized(0x1E601800, 0x6E60FC00, size) | b << 16 | a << 5 | to); }
    method rootReal(to: int, a: int, size: int) { word(sized(0x1E61C000, 0x6EE1F800, size) | a << 5 | to); }
    method negateReal(to: int, a: int, size: int) { word(sized(0x1E614000, 0x6EE0F800, size) | a << 5 | to); }
    method absoluteReal(to: int, a: int, size: int) { word(sized(0x1E60C000, 0x4EE0F800, size) | a << 5 | to); }
    method compareReal(a: int, b: int, size: int) { word(sized(0x1E602000, 0, size) | b << 16 | a << 5); }
    method toReal(to: int, from: int, size: int) { word(sized(0x9E620000, 0, size) | from << 5 | to); }
    // Hors limites, ou si ce n'est pas un nombre, le plus petit entier : ce processeur préfère le plus proche, ou 0. Change VALUE et TEMP.
    method toWhole(to: int, from: int, size: int) {
        word(sized(0x9E780000, 0, size) | from << 5 | VALUE);
        set(TEMP, 1 << 63);
        compareReal(from, from, size);
        word(0xBA410801 | VC << 12 | VALUE << 5);           // si c'est un nombre, est-ce le plus grand entier ? L'ajout de 1 déborde alors
        select(VC, to, VALUE, TEMP);
    }
    method resize(to: int, from: int, size: int) { word((if (size == 4) 0x1E22C000 else 0x1E624000) | from << 5 | to); }
    method bitsToReal(to: int, from: int) { word(0x9E670000 | from << 5 | to); }
    method realToBits(to: int, from: int) { word(0x9E660000 | from << 5 | to); }
    // Deux entiers à la fois.
    method applyPair(op: int, to: int, a: int, b: int) { word(op | b << 16 | a << 5 | to); }
    method narrow(to: int, a: int) { word(0x0F0C8400 | a << 5 | to); }                  // le milieu de chaque nombre de 16 bits
    method shiftPair(isLeft: bool, to: int, a: int, n: int) { word((if (isLeft) 0x4F005400 | 64 + n << 16 else 0x6F000400 | 128 - n << 16) | a << 5 | to); }
    method second(to: int, from: int) { word(0x4E183C00 | from << 5 | to); }                    // vers un registre ordinaire
    method twice(to: int, from: int, isReal: bool) { word((if (isReal) 0x4E080400 else 0x4E080C00) | from << 5 | to); }
    method putSecond(to: int, from: int, isReal: bool) { word((if (isReal) 0x6E180400 else 0x4E181C00) | from << 5 | to); }

    // --- Deux registres, l'un après l'autre en mémoire ---

    method storeTwo(a: int, b: int, base: int, offset: int) { word(0xA9000000 | (offset >> 3 & 0x7F) << 15 | b << 10 | base << 5 | a); }
    method loadTwo(a: int, b: int, base: int, offset: int) { word(0xA9400000 | (offset >> 3 & 0x7F) << 15 | b << 10 | base << 5 | a); }

    // Copie `count` octets, du premier au dernier. Ces trois registres changent, et TEMP.
    method copyBytes(to: int, from: int, count: int) {
        word(0xF1008000 | count << 5 | count);              // enlève 32 ; s'il y en avait moins, le reste se lit encore dans les 5 bits du bas
        word(0x54000000 | 5 << 5 | LO);
        word(0xACC10000 | 30 << 10 | from << 5 | 31);
        word(0xAC810000 | 30 << 10 | to << 5 | 31);
        word(0xF1008000 | count << 5 | count);
        word(0x54000000 | (-3 & 0x7FFFF) << 5 | HS);
        let step = (size: int, load: int, store: int, r: int) => {
            word(0x36000000 | size.lowestBit()! << 19 | 3 << 5 | count);
            word(load | size << 12 | from << 5 | r);
            word(store | size << 12 | to << 5 | r);
        };
        step(16, 0x3CC00400, 0x3C800400, 31);
        step(8, 0xF8400400, 0xF8000400, TEMP);
        step(4, 0xB8400400, 0xB8000400, TEMP);
        step(2, 0x78400400, 0x78000400, TEMP);
        step(1, 0x38400400, 0x38000400, TEMP);
    }
    // Écrit `count` fois l'octet `value`.
    method fillBytes(to: int, value: int, count: int) {
        word(0x4E010C00 | value << 5 | 31);
        word(0xF1008000 | count << 5 | count);
        word(0x54000000 | 4 << 5 | LO);
        word(0xAC810000 | 31 << 10 | to << 5 | 31);
        word(0xF1008000 | count << 5 | count);
        word(0x54000000 | (-2 & 0x7FFFF) << 5 | HS);
        let step = (size: int, store: int) => {
            word(0x36000000 | size.lowestBit()! << 19 | 2 << 5 | count);
            word(store | size << 12 | to << 5 | 31);
        };
        step(16, 0x3C800400);
        step(8, 0xFC000400);
        step(4, 0xBC000400);
        step(2, 0x7C000400);
        step(1, 0x3C000400);
    }

    // --- Sauts et appels ---

    method openFunction(count: int) { labels = [-1; count]; jumps = []; }
    method(int) label() { labels.push(-1); return labels.length - 1; }
    method place(label: int) { labels[label] = code.length; }
    method jump(label: int) { jumps.push(Hole { at: code.length, label: label }); word(0x14000000); }
    private method jumpOn(op: int, opposite: int, label: int) {
        if (!isFar) { jumps.push(Hole { at: code.length, label: label, kind: 1 }); word(op); return; }
        word(op ^ opposite | 2 << 5);
        jump(label);
    }
    method jumpIf(condition: int, label: int) { jumpOn(0x54000000 | condition, 1, label); }
    method jumpIfZero(r: int, isZero: bool, label: int) { jumpOn(0xB4000000 | (if (isZero) 0 else 1 << 24) | r, 1 << 24, label); }
    method jumpIfNegative(r: int, isNegative: bool, label: int) {
        if (!isFar) { jumps.push(Hole { at: code.length, label: label, kind: 2 }); word(0xB6F80000 | (if (isNegative) 1 << 24 else 0) | r); return; }
        compareNumber(r, 0);
        jumpIf(if (isNegative) LT else GE, label);
    }
    method finish() {
        for (let h in jumps) {
            let far = labels[h.label] - h.at >> 2;
            let bits = match (h.kind) { 0 => 26; 1 => 19; else => 14; };
            if (far >= 1 << bits - 1 || far < -(1 << bits - 1)) { throw TooFar { }; }
            let part = (far & (1 << bits) - 1) << (if (h.kind == 0) 0 else 5);
            for (let i in 0..3) { code[h.at + i] |= part >> 8 * i & 0xFF; }
        }
    }
    // Oublie ce qui a été écrit depuis cet endroit.
    method cut(at: int, holeCount: int) {
        while (code.length > at) { code.pop(); }
        while (holes.length > holeCount) { holes.pop(); }
    }

    method call(number: int) { call(number, 0); }
    method call(number: int, site: int) { holes.push(Hole { at: code.length, function: number, kind: LINKED, site: site, depth: depth }); word(0x94000000); }
    method callAt(r: int) { word(0xD63F0000 | r << 5); }
    method leave() { word(0xD65F03C0); }
    method system() { word(0xD4000001); }
    method stop() { word(0); }

    // --- Le début d'un programme ---

    override method begin(function: int) {
        move(0, SP);
        set(FRAME, 0);
        call(function);
    }
    override method beginWithC(starter: Memory, function: int) {
        set(FRAME, 0);
        set(LINK, 0);
        move(5, 0);                                         // ce qu'il faudra lancer à la fin
        load(1, Memory { base: SP }, 8);                    // le nombre d'arguments, puis leur liste
        addNumber(2, SP, 8);
        set(3, 0); set(4, 0);                               // rien à lancer avant ni après
        move(6, SP);
        load(16, starter, 8);
        word(0x10000000 | 3 << 5);                          // x0 = la suite, trois instructions plus loin
        callAt(16);
        stop();
        // La bibliothèque du C arrive ici avec les arguments dans x0 et x1, qui est à 8 octets de ce que Linux a donné.
        addNumber(SP, SP, -16);
        if (hasOwner) { openLocals(0); keepOwner(); }
        addNumber(0, 1, -8);
        call(function);
    }
    override method openLocals(first: int) { address(ARM_OWNER, Memory { block: first }); }
    // La bibliothèque du C change ARM_OWNER : ce que Gallop lui donne à appeler le retrouve là, où chaque fil a sa place.
    private method keepOwner() {
        if (!hasSlot) { return; }
        word(0xD53BD040 | TEMP);
        store(Memory { base: TEMP, offset: OWNER_PLACE }, ARM_OWNER, 8);
    }
    method findOwner() {
        word(0xD53BD040 | TEMP);
        load(ARM_OWNER, Memory { base: TEMP, offset: OWNER_PLACE }, 8);
    }
    // (le haut de sa pile, où Linux écrira 0, la fonction, son argument, la taille de la pile)
    override method spawn() {
        move(9, 2); move(10, 3); move(11, 4);
        move(4, 1); move(1, 0);
        set(0, 0x250F00); set(2, 0); set(3, 0);             // clone, avec toute la mémoire et les fichiers en commun
        set(8, 220); system();
        word(0xB4000000 | 2 << 5);                          // celui qui l'a lancé repart avec son numéro
        leave();
        set(FRAME, 0); set(LINK, 0);
        move(19, 11);
        move(0, 10);
        callAt(9);
        word(0xB4000000 | 4 << 5);
        move(1, 19);
        set(8, 215); system();                              // munmap
        set(0, 0); set(8, 93); system();                    // et ce fil s'arrête
    }
    // Par où commence un fil : son argument est l'adresse de ce qui lui appartient.
    method beginThread(function: int) {
        word(0xA9BF0000 | LINK << 10 | SP << 5 | ARM_OWNER);
        move(ARM_OWNER, 0);
        keepOwner();
        call(function);
        word(0xA8C10000 | LINK << 10 | SP << 5 | ARM_OWNER);
        leave();
    }
}

// Ce qu'écrit l'assembleur de LLVM pour les mêmes instructions, huit chiffres pour chacune.
test "écrit les instructions comme un assembleur" {
    let writes = (action: (Arm64) => void, wanted: string) => {
        let m = Arm64 { };
        action(m);
        check(m.code.map(b => b.toHex(2)).join("") == wanted);
    };
    writes(m => m.move(0, 1), "e00301aa");                                                       // mov x0, x1
    writes(m => m.move(0, SP), "e0030091");                                                      // mov x0, sp
    writes(m => m.move(SP, 3), "7f000091");                                                      // mov sp, x3
    writes(m => m.set(3, 0), "030080d2");                                                        // mov x3, #0
    writes(m => m.set(3, 5), "a30080d2");                                                        // mov x3, #5
    writes(m => m.set(3, -1), "03008092");                                                       // mov x3, #-1
    writes(m => m.set(3, -6), "a3008092");                                                       // mov x3, #-6
    writes(m => m.set(3, 0x12345), "a36884d22300a0f2");
    writes(m => m.set(9, 1 << 63), "0900f0d2");                                                  // movz x9, #0x8000, lsl #48
    writes(m => m.set(9, 0x5555555555555555), "e9f300b2");                                       // orr x9, xzr, #0x5555555555555555
    writes(m => m.set(9, 0x7FFFFFFF), "e97b40b2");                                               // orr x9, xzr, #0x7fffffff
    writes(m => m.set(9, -0x80000000), "e98361b2");                                              // mov x9, #-0x80000000
    writes(m => m.set(9, 0x123456789ABCDEF), "e9bd99d26935b1f2e9acc8f26924e0f2");
    writes(m => m.set(9, -70000), "e92d8292c9ffbff2");
    writes(m => m.load(1, Memory { base: 2 }, 8), "410040f9");                                   // ldr x1, [x2]
    writes(m => m.load(1, Memory { base: SP, offset: 24 }, 8), "e10f40f9");                      // ldr x1, [sp, #24]
    writes(m => m.load(1, Memory { base: 2, offset: 32760 }, 8), "41fc7ff9");                    // ldr x1, [x2, #32760]
    writes(m => m.load(1, Memory { base: 2, offset: 32768 }, 8), "4f204091e10140f9");
    writes(m => m.load(1, Memory { base: 2, offset: -8 }, 8), "41805ff8");                       // ldur x1, [x2, #-8]
    writes(m => m.load(1, Memory { base: 2, offset: 13 }, 8), "41d040f8");                       // ldur x1, [x2, #13]
    writes(m => m.load(1, Memory { base: 2, offset: -4000 }, 8), "4f803ed1e10140f9");
    writes(m => m.load(1, Memory { base: 2, index: 3, scale: 8 }, 8), "417863f8");               // ldr x1, [x2, x3, lsl #3]
    writes(m => m.load(1, Memory { base: 2, index: 3 }, 8), "416863f8");                         // ldr x1, [x2, x3]
    writes(m => m.load(1, Memory { base: 2, index: 3, scale: 8, offset: 16 }, 8), "4f0c038be10940f9");
    writes(m => m.load(1, Memory { base: 2, index: 3, scale: 4 }, 8), "4f08038be10140f9");
    writes(m => m.load(1, Memory { base: SP, index: 3, scale: 8, offset: 16 }, 8), "ef6f238be10940f9");
    writes(m => m.load(1, Memory { base: 2, index: 3, scale: 8, offset: 100000 }, 8), "4f604091ef811a91e17963f8");
    writes(m => m.load(1, Memory { base: 2, offset: 0x12345678 }, 8), "0fcf8ad28f46a2f24f000f8be10140f9");
    writes(m => m.load(1, Memory { base: 2, offset: 4 }, 4), "410440b9");                        // ldr w1, [x2, #4]
    writes(m => m.load(1, Memory { base: 2, offset: 4 }, -4), "410480b9");                       // ldrsw x1, [x2, #4]
    writes(m => m.load(1, Memory { base: 2, offset: 4 }, 2), "41084079");                        // ldrh w1, [x2, #4]
    writes(m => m.load(1, Memory { base: 2, offset: 4 }, -2), "41088079");                       // ldrsh x1, [x2, #4]
    writes(m => m.load(1, Memory { base: 2, offset: 4 }, 1), "41104039");                        // ldrb w1, [x2, #4]
    writes(m => m.load(1, Memory { base: 2, offset: 4 }, -1), "41108039");                       // ldrsb x1, [x2, #4]
    writes(m => m.load(1, Memory { base: 2, offset: -4 }, -1), "41c09f38");                      // ldursb x1, [x2, #-4]
    writes(m => m.load(1, Memory { base: 2, index: 5, scale: 4 }, -4), "4178a5b8");              // ldrsw x1, [x2, x5, lsl #2]
    writes(m => m.load(1, Memory { base: 2, index: 5 }, 1), "41686538");                         // ldrb w1, [x2, x5]
    writes(m => m.store(Memory { base: 2 }, 7, 8), "470000f9");                                  // str x7, [x2]
    writes(m => m.store(Memory { base: 2 }, 7, 4), "470000b9");                                  // str w7, [x2]
    writes(m => m.store(Memory { base: 2 }, 7, 2), "47000079");                                  // strh w7, [x2]
    writes(m => m.store(Memory { base: 2, index: 1, scale: 2 }, 7, 2), "47782178");              // strh w7, [x2, x1, lsl #1]
    writes(m => m.store(Memory { base: 2 }, ZERO, 1), "5f000039");                               // strb wzr, [x2]
    writes(m => m.loadReal(1, Memory { base: 2, offset: 8 }, 8), "410440fd");                    // ldr d1, [x2, #8]
    writes(m => m.loadReal(1, Memory { base: 2, offset: 8 }, 4), "410840bd");                    // ldr s1, [x2, #8]
    writes(m => m.loadReal(1, Memory { base: 2, offset: 32 }, 16), "4108c03d");                  // ldr q1, [x2, #32]
    writes(m => m.loadReal(1, Memory { base: 2, offset: 24 }, 16), "4180c13c");                  // ldur q1, [x2, #24]
    writes(m => m.loadReal(1, Memory { base: 2, index: 3, scale: 8 }, 16), "4f0c038be101c03d");
    writes(m => m.loadReal(1, Memory { base: 2, index: 3 }, 16), "4168e33c");                    // ldr q1, [x2, x3]
    writes(m => m.storeReal(Memory { base: 2, offset: 8 }, 1, 8), "410400fd");                   // str d1, [x2, #8]
    writes(m => m.storeReal(Memory { base: 2 }, 1, 4), "410000bd");                              // str s1, [x2]
    writes(m => m.storeReal(Memory { base: 2 }, 30, 16), "5e00803d");                            // str q30, [x2]
    writes(m => m.address(4, Memory { base: 2, index: 3, scale: 8, offset: 16 }), "440c038b84400091");
    writes(m => m.addNumber(4, 2, 0), "e40302aa");                                               // mov x4, x2
    writes(m => m.addNumber(4, 2, 4095), "44fc3f91");                                            // add x4, x2, #4095
    writes(m => m.addNumber(4, 2, -4096), "440440d1");                                           // sub x4, x2, #1, lsl #12
    writes(m => m.addNumber(4, 2, 5000), "4404409184200e91");
    writes(m => m.addNumber(2, 2, 0x1000001), "2f0080d20f20a0f242000f8b");
    writes(m => m.addNumber(SP, SP, -0x1000010), "ef018092efdfbff2ff632f8b");
    writes(m => m.addNumber(4, SP, 0x1000010), "040280d20420a0f2e463248b");
    writes(m => m.applyNumber(0x92, 1, 2, 255), "411c4092");                                     // and x1, x2, #255
    writes(m => m.applyNumber(0xB2, 1, 2, 6), "41047fb2");                                       // orr x1, x2, #6
    writes(m => m.applyNumber(0xD2, 1, 2, 63), "411440d2");                                      // eor x1, x2, #63
    writes(m => m.applyNumber(0x92, 1, 2, -8), "41f07d92");                                      // and x1, x2, #-8
    writes(m => m.applyNumber(0x92, 1, 2, 5), "af0080d241000f8a");
    writes(m => m.applyNumber(0xB2, 1, 2, 5), "af0080d241000faa");
    writes(m => m.applyNumber(0xD2, 1, 2, 0), "0f0080d241000fca");
    writes(m => m.applyNumber(0x92, 1, 2, 1 << 63 | 1), "41044192");                             // and x1, x2, #0x8000000000000001
    writes(m => m.applyNumber(0x92, 1, 2, 0x0F0F0F0F0F0F0F0F), "41cc0092");                      // and x1, x2, #0x0f0f0f0f0f0f0f0f
    writes(m => m.applyNumber(0x92, 1, 2, 0x00FF00FF00FF00FF), "419c0092");                      // and x1, x2, #0x00ff00ff00ff00ff
    writes(m => m.applyNumber(0x92, 1, 2, 0xFFFFFFFF), "417c4092");                              // and x1, x2, #0xffffffff
    writes(m => m.applyNumber(0x92, 1, 2, ~0x00FF00FF00FF00FF), "419c0892");                     // and x1, x2, #0xff00ff00ff00ff00
    writes(m => m.applyNumber(0x92, 1, 2, 0x7FFFFFFFFFFFFFFE), "41f47f92");                      // and x1, x2, #0x7ffffffffffffffe
    writes(m => m.apply(0x8B, 1, 2, 3), "4100038b");                                             // add x1, x2, x3
    writes(m => m.apply(0xCB, 1, 2, 3), "410003cb");                                             // sub x1, x2, x3
    writes(m => m.apply(0x8A, 1, 2, 3), "4100038a");                                             // and x1, x2, x3
    writes(m => m.apply(0xAA, 1, 2, 3), "410003aa");                                             // orr x1, x2, x3
    writes(m => m.apply(0xCA, 1, 2, 3), "410003ca");                                             // eor x1, x2, x3
    writes(m => m.apply(0x8B, 1, 2, 3, 4), "4110038b");                                          // add x1, x2, x3, lsl #4
    writes(m => m.multiply(1, 2, 3), "417c039b");                                                // mul x1, x2, x3
    writes(m => m.multiplyLess(1, 2, 3, 4), "4190039b");                                         // msub x1, x2, x3, x4
    writes(m => m.highPart(1, 2, 3, true), "417c439b");                                          // smulh x1, x2, x3
    writes(m => m.highPart(1, 2, 3, false), "417cc39b");                                         // umulh x1, x2, x3
    writes(m => m.divide(1, 2, 3, true), "410cc39a");                                            // sdiv x1, x2, x3
    writes(m => m.divide(1, 2, 3, false), "4108c39a");                                           // udiv x1, x2, x3
    writes(m => m.shift(0, 1, 2, 3), "41f07dd3");                                                // lsl x1, x2, #3
    writes(m => m.shift(1, 1, 2, 3), "41fc43d3");                                                // lsr x1, x2, #3
    writes(m => m.shift(2, 1, 2, 3), "41fc4393");                                                // asr x1, x2, #3
    writes(m => m.shift(0, 1, 2, 0), "41fc40d3");                                                // lsl x1, x2, #0
    writes(m => m.shift(0, 1, 2, 63), "410041d3");                                               // lsl x1, x2, #63
    writes(m => m.shiftBy(0, 1, 2, 3), "4120c39a");                                              // lsl x1, x2, x3
    writes(m => m.shiftBy(1, 1, 2, 3), "4124c39a");                                              // lsr x1, x2, x3
    writes(m => m.shiftBy(2, 1, 2, 3), "4128c39a");                                              // asr x1, x2, x3
    writes(m => m.negate(1, 2), "e10302cb");                                                     // neg x1, x2
    writes(m => m.invert(1, 2), "e10322aa");                                                     // mvn x1, x2
    writes(m => m.countZeros(1, 2), "4110c0da");                                                 // clz x1, x2
    writes(m => m.reverseBits(1, 2), "4100c0da");                                                // rbit x1, x2
    writes(m => m.compare(1, 2), "3f0002eb");                                                    // cmp x1, x2
    writes(m => m.compareNumber(1, 5), "3f1400f1");                                              // cmp x1, #5
    writes(m => m.compareNumber(1, -5), "3f1400b1");                                             // cmn x1, #5
    writes(m => m.compareNumber(1, 8192), "3f0840f1");                                           // cmp x1, #2, lsl #12
    writes(m => m.compareNumber(1, 5000), "0f7182d23f000feb");
    writes(m => m.compareNumber(1, 1 << 63), "0f00f0d23f000feb");
    writes(m => m.setIf(LT, 1), "e1a79f9a");                                                     // cset x1, lt
    writes(m => m.select(VC, 1, 2, 3), "4170839a");                                              // csel x1, x2, x3, vc
    writes(m => m.loadFresh(1, 2), "41fcdf88");                                                  // ldar w1, [x2]
    writes(m => m.loadAlone(1, 2, true), "41fc5fc8");                                            // ldaxr x1, [x2]
    writes(m => m.loadAlone(1, 2, false), "41fc5f88");                                           // ldaxr w1, [x2]
    writes(m => m.storeAlone(3, 1, 2, true), "41fc03c8");                                        // stlxr w3, x1, [x2]
    writes(m => m.storeAlone(3, 1, 2, false), "41fc0388");                                       // stlxr w3, w1, [x2]
    writes(m => m.fence(), "bf3b03d5");                                                          // dmb ish
    writes(m => m.moveReal(1, 2), "411ca24e");                                                   // mov v1.16b, v2.16b
    writes(m => m.clearReal(1), "01e4006f");                                                     // movi v1.2d, #0
    writes(m => m.setReal(1, shortReal(0x3FF0000000000000, 8), 8), "01106e1e");                  // fmov d1, #1.0
    writes(m => m.setReal(1, shortReal(0x40000000, 4), 4), "0110201e");                          // fmov s1, #2.0
    writes(m => m.setReal(1, shortReal(0x3FE0000000000000, 8), 8), "01106c1e");                  // fmov d1, #0.5
    writes(m => m.clearReal(2), "02e4006f");                                                     // movi v2.2d, #0
    writes(m => m.addReal(1, 2, 3, 8), "4128631e");                                              // fadd d1, d2, d3
    writes(m => m.addReal(1, 2, 3, 4), "4128231e");                                              // fadd s1, s2, s3
    writes(m => m.addReal(1, 2, 3, 16), "41d4634e");                                             // fadd v1.2d, v2.2d, v3.2d
    writes(m => m.subtractReal(1, 2, 3, 8), "4138631e");                                         // fsub d1, d2, d3
    writes(m => m.subtractReal(1, 2, 3, 4), "4138231e");                                         // fsub s1, s2, s3
    writes(m => m.subtractReal(1, 2, 3, 16), "41d4e34e");                                        // fsub v1.2d, v2.2d, v3.2d
    writes(m => m.multiplyReal(1, 2, 3, 8), "4108631e");                                         // fmul d1, d2, d3
    writes(m => m.multiplyReal(1, 2, 3, 4), "4108231e");                                         // fmul s1, s2, s3
    writes(m => m.multiplyReal(1, 2, 3, 16), "41dc636e");                                        // fmul v1.2d, v2.2d, v3.2d
    writes(m => m.divideReal(1, 2, 3, 8), "4118631e");                                           // fdiv d1, d2, d3
    writes(m => m.divideReal(1, 2, 3, 4), "4118231e");                                           // fdiv s1, s2, s3
    writes(m => m.divideReal(1, 2, 3, 16), "41fc636e");                                          // fdiv v1.2d, v2.2d, v3.2d
    writes(m => m.rootReal(1, 2, 8), "41c0611e");                                                // fsqrt d1, d2
    writes(m => m.rootReal(1, 2, 4), "41c0211e");                                                // fsqrt s1, s2
    writes(m => m.rootReal(1, 2, 16), "41f8e16e");                                               // fsqrt v1.2d, v2.2d
    writes(m => m.negateReal(1, 2, 8), "4140611e");                                              // fneg d1, d2
    writes(m => m.negateReal(1, 2, 4), "4140211e");                                              // fneg s1, s2
    writes(m => m.negateReal(1, 2, 16), "41f8e06e");                                             // fneg v1.2d, v2.2d
    writes(m => m.absoluteReal(1, 2, 8), "41c0601e");                                            // fabs d1, d2
    writes(m => m.absoluteReal(1, 2, 4), "41c0201e");                                            // fabs s1, s2
    writes(m => m.absoluteReal(1, 2, 16), "41f8e04e");                                           // fabs v1.2d, v2.2d
    writes(m => m.compareReal(1, 2, 8), "2020621e");                                             // fcmp d1, d2
    writes(m => m.compareReal(1, 2, 4), "2020221e");                                             // fcmp s1, s2
    writes(m => m.toReal(1, 2, 8), "4100629e");                                                  // scvtf d1, x2
    writes(m => m.toReal(1, 2, 4), "4100229e");                                                  // scvtf s1, x2
    writes(m => m.toWhole(1, 2, 8), "4e00789e0f00f0d24020621ec17941bac1718f9a");
    writes(m => m.toWhole(1, 2, 4), "4e00389e0f00f0d24020221ec17941bac1718f9a");
    writes(m => m.resize(1, 2, 8), "4140621e");                                                  // fcvt s1, d2
    writes(m => m.resize(1, 2, 4), "41c0221e");                                                  // fcvt d1, s2
    writes(m => m.bitsToReal(1, 2), "4100679e");                                                 // fmov d1, x2
    writes(m => m.realToBits(1, 2), "4100669e");                                                 // fmov x1, d2
    writes(m => m.applyPair(0x4EE08400, 1, 2, 3), "4184e34e");                                   // add v1.2d, v2.2d, v3.2d
    writes(m => m.applyPair(0x6EE08400, 1, 2, 3), "4184e36e");                                   // sub v1.2d, v2.2d, v3.2d
    writes(m => m.applyPair(0x4E201C00, 1, 2, 3), "411c234e");                                   // and v1.16b, v2.16b, v3.16b
    writes(m => m.applyPair(0x4EA01C00, 1, 2, 3), "411ca34e");                                   // orr v1.16b, v2.16b, v3.16b
    writes(m => m.applyPair(0x6E201C00, 1, 2, 3), "411c236e");                                   // eor v1.16b, v2.16b, v3.16b
    writes(m => m.applyPair(0x6E208C00, 1, 2, 3), "418c236e");                                   // cmeq v1.16b, v2.16b, v3.16b
    writes(m => m.narrow(1, 2), "41840c0f");                                                     // shrn v1.8b, v2.8h, #4
    writes(m => m.shiftPair(true, 1, 2, 3), "4154434f");                                         // shl v1.2d, v2.2d, #3
    writes(m => m.shiftPair(false, 1, 2, 3), "41047d6f");                                        // ushr v1.2d, v2.2d, #3
    writes(m => m.shiftPair(false, 1, 2, 63), "4104416f");                                       // ushr v1.2d, v2.2d, #63
    writes(m => m.second(1, 2), "413c184e");                                                     // mov x1, v2.d[1]
    writes(m => m.twice(1, 2, true), "4104084e");                                                // dup v1.2d, v2.d[0]
    writes(m => m.twice(1, 2, false), "410c084e");                                               // dup v1.2d, x2
    writes(m => m.putSecond(1, 2, true), "4104186e");                                            // mov v1.d[1], v2.d[0]
    writes(m => m.putSecond(1, 2, false), "411c184e");                                           // mov v1.d[1], x2
    writes(m => m.storeTwo(1, 2, SP, 16), "e10b01a9");                                           // stp x1, x2, [sp, #16]
    writes(m => m.loadTwo(1, 2, SP, -16), "e10b7fa9");                                           // ldp x1, x2, [sp, #-16]
    writes(m => m.copyBytes(14, 16, 17), "318200f1a30000541f7ac1acdf7981ac318200f1a2ffff54710020361f06c13cdf05813c710018360f8640f8cf8500f8710010360f4640b8cf4500b871000836"
        + "0f264078cf250078710000360f164038cf150038");
    writes(m => m.fillBytes(14, 16, 17), "1f0e014e318200f183000054df7d81ac318200f1c2ffff5451002036df05813c51001836df8500fc51001036df4500bc51000836df25007c51000036df15003c");
    writes(m => m.callAt(17), "20023fd6");                                                       // blr x17
    writes(m => m.leave(), "c0035fd6");                                                          // ret
    writes(m => m.system(), "010000d4");                                                         // svc #0
    writes(m => m.stop(), "00000000");                                                           // udf #0
    writes(m => m.findOwner(), "4fd03bd5fc0940f9");
    writes(m => m.spawn(), "e90302aaea0303aaeb0304aae40301aae10300aa00e081d2a004a0f2020080d2030080d2881b80d2010000d4400000b4c0035fd61d0080d21e0080d2f3030baa"
        + "e0030aaa20013fd6800000b4e10313aae81a80d2010000d4000080d2a80b80d2010000d4");
}
