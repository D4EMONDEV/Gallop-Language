// Les instructions d'un processeur x86-64, écrites octet par octet.

let RAX = 0; let RCX = 1; let RDX = 2; let RBX = 3; let RSP = 4; let RBP = 5; let RSI = 6; let RDI = 7;
let R8 = 8; let R9 = 9; let R10 = 10; let R11 = 11; let R12 = 12; let R13 = 13; let R14 = 14; let R15 = 15;

// Un endroit de la mémoire : base + index × scale + offset, ou un bloc de données à la place de la base.
struct Memory {
    base: int = -1;
    index: int = -1;
    scale: int = 1;
    offset: int = 0;
    block: int = -1;
}

// Une adresse à écrire plus tard, quand tout aura sa place.
struct Hole {
    at: int;
    label: int = -1;            // une étiquette de la fonction en cours
    function: int = -1;
    block: int = -1;
    offset: int = 0;
}

class Machine {
    let code: int[] = [];               // un octet par case
    let holes: Hole[] = [];             // les fonctions et les blocs, dont l'adresse n'est connue qu'à la fin
    private var labels: int[] = [];     // l'endroit de chaque étiquette de la fonction en cours
    private var jumps: Hole[] = [];

    method byte(b: int) { code.push(b); }
    method four(n: int) { code.pushLittleInt(n & 0xFFFFFFFF, 4); }
    method eight(n: int) { code.pushLittleInt(n, 8); }

    // --- Forme générale ---

    private method opcode(op: int) {
        if (op > 0xFFFF) { code.push(op >> 16); }
        if (op > 0xFF) { code.push(op >> 8 & 0xFF); }
        code.push(op & 0xFF);
    }

    private method rex(prefix: int, isWide: bool, reg: int, index: int, base: int, isForced: bool) {
        if (prefix != 0) { code.push(prefix); }
        let bits = (if (isWide) 8 else 0) | (reg >> 3 & 1) << 2 | (index >> 3 & 1) << 1 | base >> 3 & 1;
        if (bits != 0 || isForced) { code.push(0x40 | bits); }
    }

    // Deux registres. `isByte` : l'un d'eux est un octet, et rsi ou rdi demandent alors un préfixe.
    method pair(prefix: int, isWide: bool, op: int, reg: int, rm: int, isByte: bool) {
        rex(prefix, isWide, reg, 0, rm, isByte && (reg >= 4 || rm >= 4));
        opcode(op);
        code.push(0xC0 | (reg & 7) << 3 | rm & 7);
    }

    // Un registre et la mémoire.
    method at(prefix: int, isWide: bool, op: int, reg: int, m: Memory, isByte: bool) {
        rex(prefix, isWide, reg, max(m.index, 0), max(m.base, 0), isByte && reg >= 4);
        opcode(op);
        let r = (reg & 7) << 3;
        let sib = (if (m.scale == 8) 0xC0 else if (m.scale == 4) 0x80 else if (m.scale == 2) 0x40 else 0) | (if (m.index >= 0) m.index & 7 else 4) << 3;
        if (m.base < 0) {               // un bloc, ou un nombre : son adresse tient sur 4 octets
            code.push(0x04 | r);
            code.push(sib | 5);
            if (m.block >= 0) { holes.push(Hole { at: code.length, block: m.block, offset: m.offset }); four(0); } else { four(m.offset); }
            return;
        }
        let isShort = m.offset >= -128 && m.offset < 128;
        let mode = if (m.offset == 0 && (m.base & 7) != RBP) 0 else if (isShort) 0x40 else 0x80;
        if (m.index >= 0 || (m.base & 7) == RSP) { code.push(mode | 0x04 | r); code.push(sib | m.base & 7); }
        else { code.push(mode | r | m.base & 7); }
        if (mode == 0x40) { code.push(m.offset & 0xFF); } else if (mode == 0x80) { four(m.offset); }
    }

    // --- Entiers ---

    method move(to: int, from: int) { if (to != from) { pair(0, true, 0x89, from, to, false); } }

    method set(to: int, n: int) {
        if (n == 0) { pair(0, false, 0x31, to, to, false); }
        else { setKeeping(to, n); }
    }
    // Sans toucher au résultat de la dernière comparaison.
    method setKeeping(to: int, n: int) {
        if (n >= 0 && n <= 0xFFFFFFFF) { rex(0, false, 0, 0, to, false); code.push(0xB8 | to & 7); four(n); }
        else if (n >= -0x80000000 && n < 0) { pair(0, true, 0xC7, 0, to, false); four(n); }
        else { rex(0, true, 0, 0, to, false); code.push(0xB8 | to & 7); eight(n); }
    }

    method load(to: int, m: Memory, size: int) {
        match (size) {
            8 => at(0, true, 0x8B, to, m, false);
            4 => at(0, false, 0x8B, to, m, false);
            -4 => at(0, true, 0x63, to, m, false);
            2 => at(0, false, 0x0FB7, to, m, false);
            -2 => at(0, true, 0x0FBF, to, m, false);
            -1 => at(0, true, 0x0FBE, to, m, false);
            else => at(0, false, 0x0FB6, to, m, false);
        }
    }
    method store(m: Memory, from: int, size: int) {
        match (size) {
            8 => at(0, true, 0x89, from, m, false);
            4 => at(0, false, 0x89, from, m, false);
            2 => at(0x66, false, 0x89, from, m, false);
            else => at(0, false, 0x88, from, m, true);
        }
    }
    method storeNumber(m: Memory, n: int, size: int) {
        match (size) {
            8 => { at(0, true, 0xC7, 0, m, false); four(n); }
            4 => { at(0, false, 0xC7, 0, m, false); four(n); }
            2 => { at(0x66, false, 0xC7, 0, m, false); code.pushLittleInt(n & 0xFFFF, 2); }
            else => { at(0, false, 0xC6, 0, m, false); code.push(n & 0xFF); }
        }
    }
    method address(to: int, m: Memory) {
        if (m.block >= 0 && m.index < 0) {
            rex(0, false, 0, 0, to, false); code.push(0xB8 | to & 7);
            holes.push(Hole { at: code.length, block: m.block, offset: m.offset });
            four(0);
            return;
        }
        at(0, true, 0x8D, to, m, false);
    }
    method function(to: int, number: int) {
        rex(0, false, 0, 0, to, false); code.push(0xB8 | to & 7);
        holes.push(Hole { at: code.length, function: number });
        four(0);
    }

    // add 0x01, or 0x09, and 0x21, sub 0x29, xor 0x31, cmp 0x39
    method apply(op: int, to: int, from: int) { pair(0, true, op, from, to, false); }
    method applyFrom(op: int, to: int, m: Memory) { at(0, true, op + 2, to, m, false); }
    method applyTo(op: int, m: Memory, from: int) { at(0, true, op, from, m, false); }
    method applyNumber(op: int, to: int, n: int) {
        let isShort = n >= -128 && n < 128;
        // « and » d'un nombre positif : 32 bits suffisent
        pair(0, op != 0x21 || n < 0, if (isShort) 0x83 else 0x81, op >> 3, to, false);
        if (isShort) { code.push(n & 0xFF); } else { four(n); }
    }
    method applyNumberTo(op: int, m: Memory, n: int, size: int) {
        let isShort = n >= -128 && n < 128;
        if (size == 1) { at(0, false, 0x80, op >> 3, m, false); code.push(n & 0xFF); return; }
        at(if (size == 2) 0x66 else 0, size == 8, if (isShort) 0x83 else 0x81, op >> 3, m, false);
        if (isShort) { code.push(n & 0xFF); } else if (size == 2) { code.pushLittleInt(n & 0xFFFF, 2); } else { four(n); }
    }
    method multiply(to: int, from: int) { pair(0, true, 0x0FAF, to, from, false); }
    method multiplyFrom(to: int, m: Memory) { at(0, true, 0x0FAF, to, m, false); }
    method multiplyNumber(to: int, from: int, n: int) {
        let isShort = n >= -128 && n < 128;
        pair(0, true, if (isShort) 0x6B else 0x69, to, from, false);
        if (isShort) { code.push(n & 0xFF); } else { four(n); }
    }
    // 2 : inverse les bits ; 3 : change le signe ; 4 : multiplie rax, sans signe, vers rdx et rax ; 6 et 7 : divise rdx et rax
    method alone(which: int, r: int) { pair(0, true, 0xF7, which, r, false); }
    method extendSign() { code.push(0x48); code.push(0x99); }                       // rax vers rdx
    // 4 : vers la gauche ; 5 : vers la droite ; 7 : en gardant le signe
    method shift(kind: int, r: int, count: int) { pair(0, true, 0xC1, kind, r, false); code.push(count); }
    method shiftBy(kind: int, r: int) { pair(0, true, 0xD3, kind, r, false); }      // de rcx
    method lowestBit(to: int, from: int) { pair(0, true, 0x0FBC, to, from, false); }
    method highestBit(to: int, from: int) { pair(0, true, 0x0FBD, to, from, false); }
    method test(a: int, b: int) { pair(0, true, 0x85, b, a, false); }
    method setIf(condition: int, to: int) { pair(0, false, 0x0F90 | condition, 0, to, true); }
    method widenByte(to: int, from: int) { pair(0, false, 0x0FB6, to, from, true); }
    method push(r: int) { rex(0, false, 0, 0, r, false); code.push(0x50 | r & 7); }
    method pop(r: int) { rex(0, false, 0, 0, r, false); code.push(0x58 | r & 7); }

    // --- Nombres à virgule, dans les registres xmm ---

    private method(int) kindOf(size: int) { return if (size == 4) 0xF3 else 0xF2; }

    method moveReal(to: int, from: int) { if (to != from) { pair(0, false, 0x0F28, to, from, false); } }
    method loadReal(to: int, m: Memory, size: int) { at(kindOf(size), false, 0x0F10, to, m, false); }
    method storeReal(m: Memory, from: int, size: int) { at(kindOf(size), false, 0x0F11, from, m, false); }
    // sqrt 0x51, add 0x58, mul 0x59, sub 0x5C, div 0x5E
    method applyReal(op: int, to: int, from: int, size: int) { pair(kindOf(size), false, 0x0F00 | op, to, from, false); }
    method applyRealFrom(op: int, to: int, m: Memory, size: int) { at(kindOf(size), false, 0x0F00 | op, to, m, false); }
    method compareReal(a: int, b: int, size: int) { pair(if (size == 4) 0 else 0x66, false, 0x0F2E, a, b, false); }
    method exclusiveReal(to: int, from: int) { pair(0, false, 0x0F57, to, from, false); }
    method toReal(to: int, from: int, size: int) { pair(kindOf(size), true, 0x0F2A, to, from, false); }
    method toWhole(to: int, from: int, size: int) { pair(kindOf(size), true, 0x0F2C, to, from, false); }
    method resize(to: int, from: int, size: int) { pair(kindOf(size), false, 0x0F5A, to, from, false); }
    method bitsToReal(to: int, from: int) { pair(0x66, true, 0x0F6E, to, from, false); }
    method realToBits(to: int, from: int) { pair(0x66, true, 0x0F7E, from, to, false); }

    // --- Sauts et appels ---

    method begin(count: int) { labels = [-1; count]; jumps = []; }
    method place(label: int) { labels[label] = code.length; }
    method jump(label: int) { code.push(0xE9); jumps.push(Hole { at: code.length, label: label }); four(0); }
    method jumpIf(condition: int, label: int) { code.push(0x0F); code.push(0x80 | condition); jumps.push(Hole { at: code.length, label: label }); four(0); }
    method finish() { for (let h in jumps) { fill(h.at, labels[h.label] - h.at - 4); } }
    method call(number: int) { code.push(0xE8); holes.push(Hole { at: code.length, function: number, offset: 1 }); four(0); }
    method callAt(r: int) { pair(0, false, 0xFF, 2, r, false); }
    method leave() { code.push(0xC3); }
    method system() { code.push(0x0F); code.push(0x05); }
    method stop() { code.push(0x0F); code.push(0x0B); }
    method raw(bytes: int[]) { code.pushAll(bytes); }

    method fill(at: int, value: int) { for (let i in 0..<4) { code[at + i] = value >> 8 * i & 0xFF; } }
}

private method(string) written(action: (Machine) => void) {
    let m = Machine { };
    action(m);
    return m.code.map(b => b.toHex(2)).join(" ");
}

test "écrit les instructions comme les attend le processeur" {
    check(written(m => m.move(RAX, RDI)) == "48 89 f8");
    check(written(m => m.move(R12, RSI)) == "49 89 f4");
    check(written(m => m.set(RCX, 0)) == "31 c9");
    check(written(m => m.set(R9, 5)) == "41 b9 05 00 00 00");
    check(written(m => m.set(RAX, -1)) == "48 c7 c0 ff ff ff ff");
    check(written(m => m.load(RAX, Memory { base: RSP, offset: 8 }, 8)) == "48 8b 44 24 08");
    check(written(m => m.load(RCX, Memory { base: R13 }, 1)) == "41 0f b6 4d 00");
    check(written(m => m.load(RDX, Memory { base: RBX, index: R9, scale: 8, offset: 16 }, 8)) == "4a 8b 54 cb 10");
    check(written(m => m.store(Memory { base: RDI }, RSI, 1)) == "40 88 37");
    check(written(m => m.applyNumber(0x29, RSP, 200)) == "48 81 ec c8 00 00 00");
    check(written(m => m.multiplyNumber(RAX, RDX, 10)) == "48 6b c2 0a");
    check(written(m => m.applyReal(0x58, 1, 9, 8)) == "f2 41 0f 58 c9");
    check(written(m => m.toWhole(RAX, 0, 8)) == "f2 48 0f 2c c0");
}
