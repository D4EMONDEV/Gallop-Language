// Les instructions d'un processeur x86-64, écrites octet par octet, et le fichier exécutable qui les contient.

let RAX = 0; let RCX = 1; let RDX = 2; let RBX = 3; let RSP = 4; let RBP = 5; let RSI = 6; let RDI = 7;
let R8 = 8; let R9 = 9; let R10 = 10; let R11 = 11; let R12 = 12; let R13 = 13; let R14 = 14; let R15 = 15;

// Les conditions d'un saut, telles que le processeur les numérote ; condition ^ 1 est son contraire.
let EQUAL = 4; let NOT_EQUAL = 5; let LESS = 12; let GREATER_EQUAL = 13; let LESS_EQUAL = 14; let GREATER = 15;

let ORIGIN = 0x400000;      // l'adresse où Linux range le programme
let HEADER = 120;           // ce qui précède le code dans le fichier

private struct Hole { at: int; label: int; }

class Machine {
    let code: int[] = [];               // un octet par case
    let texts: int[] = [];              // les textes, rangés après le code
    private let labels: int[] = [];     // l'endroit de chaque étiquette, -1 tant qu'on ne le connaît pas
    private let holes: Hole[] = [];     // les sauts vers une étiquette
    private let textHoles: Hole[] = []; // les adresses de textes

    method(int) label() { labels.push(-1); return labels.length - 1; }
    method place(label: int) { labels[label] = code.length; }

    private method rex(reg: int, index: int, base: int) { code.push(0x48 | (reg >> 3) << 2 | (index >> 3) << 1 | base >> 3); }
    // Deux registres.
    private method pair(op: int, reg: int, base: int) { rex(reg, 0, base); code.push(op); code.push(0xC0 | (reg & 7) << 3 | base & 7); }
    // Un registre, et la case de la pile à cette distance de rbp.
    private method slot(op: int, reg: int, offset: int) { rex(reg, 0, RBP); code.push(op); code.push(0x85 | (reg & 7) << 3); code.pushLittleInt(offset & 0xFFFFFFFF, 4); }

    method move(to: int, from: int) { if (to != from) { pair(0x89, from, to); } }
    method set(to: int, value: int) {
        if (value == 0) { zero(to); }
        else if (value >= -0x80000000 && value <= 0x7FFFFFFF) { rex(0, 0, to); code.push(0xC7); code.push(0xC0 | to & 7); code.pushLittleInt(value & 0xFFFFFFFF, 4); }
        else { rex(0, 0, to); code.push(0xB8 | to & 7); for (let i in 0..<8) { code.push(value >>> 8 * i & 0xFF); } }
    }
    method zero(r: int) { pair(0x31, r, r); }
    method load(to: int, offset: int) { slot(0x8B, to, offset); }
    method store(offset: int, from: int) { slot(0x89, from, offset); }

    // add 0x01, or 0x09, and 0x21, sub 0x29, xor 0x31, cmp 0x39
    method apply(op: int, to: int, from: int) { pair(op, from, to); }
    method applySlot(op: int, to: int, offset: int) { slot(op + 2, to, offset); }
    method applyNumber(op: int, to: int, value: int) {
        rex(0, 0, to);
        let isShort = value >= -128 && value < 128;
        code.push(if (isShort) 0x83 else 0x81);
        code.push(0xC0 | op & 0x38 | to & 7);
        if (isShort) { code.push(value & 0xFF); } else { code.pushLittleInt(value & 0xFFFFFFFF, 4); }
    }
    method multiply(to: int, from: int) { rex(to, 0, from); code.push(0x0F); code.push(0xAF); code.push(0xC0 | (to & 7) << 3 | from & 7); }
    method multiplySlot(to: int, offset: int) { rex(to, 0, RBP); code.push(0x0F); code.push(0xAF); code.push(0x85 | (to & 7) << 3); code.pushLittleInt(offset & 0xFFFFFFFF, 4); }
    method negate(r: int) { rex(0, 0, r); code.push(0xF7); code.push(0xD8 | r & 7); }
    method invert(r: int) { rex(0, 0, r); code.push(0xF7); code.push(0xD0 | r & 7); }
    method shift(kind: int, r: int, count: int) { rex(0, 0, r); code.push(0xC1); code.push(0xC0 | kind << 3 | r & 7); code.push(count); }     // 4 : gauche, 5 : droite, 7 : garde le signe
    method divide(by: int) { code.push(0x48); code.push(0x99); rex(0, 0, by); code.push(0xF7); code.push(0xF8 | by & 7); }                   // rax et rdx
    method test(r: int) { pair(0x85, r, r); }
    method push(r: int) { if (r >= 8) { code.push(0x41); } code.push(0x50 | r & 7); }
    method pop(r: int) { if (r >= 8) { code.push(0x41); } code.push(0x58 | r & 7); }
    method setIf(condition: int, r: int) { code.push(0x40 | r >> 3); code.push(0x0F); code.push(0x90 | condition); code.push(0xC0 | r & 7); rex(r, 0, r); code.push(0x0F); code.push(0xB6); code.push(0xC0 | (r & 7) << 3 | r & 7); }

    private method toward(label: int) { holes.push(Hole { at: code.length, label: label }); code.pushLittleInt(0, 4); }
    method jump(label: int) { code.push(0xE9); toward(label); }
    method jumpIf(condition: int, label: int) { code.push(0x0F); code.push(0x80 | condition); toward(label); }
    method call(label: int) { code.push(0xE8); toward(label); }
    method leave() { code.push(0xC9); code.push(0xC3); }
    method system() { code.push(0x0F); code.push(0x05); }
    method raw(bytes: int[]) { code.pushAll(bytes); }

    // L'adresse de ce texte, dont renvoie le nombre d'octets.
    method(int) text(to: int, value: string) {
        rex(to, 0, 0); code.push(0x8D); code.push(0x05 | (to & 7) << 3);       // lea to, [rip + ...]
        textHoles.push(Hole { at: code.length, label: texts.length });
        code.pushLittleInt(0, 4);
        let bytes = value.toBytes();
        texts.pushAll(bytes);
        return bytes.length;
    }

    private method fill(at: int, value: int) { for (let i in 0..<4) { code[at + i] = value >> 8 * i & 0xFF; } }

    // Le fichier entier : l'en-tête que lit Linux, le code, puis les textes. `start` : la première instruction.
    method(int[]) program(start: int, memory: int) {
        for (let h in holes) { fill(h.at, labels[h.label] - h.at - 4); }
        for (let h in textHoles) { fill(h.at, code.length + h.label - h.at - 4); }
        let size = HEADER + code.length + texts.length;
        let file = [0x7F, 0x45, 0x4C, 0x46, 2, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0];      // « ELF », 64 bits
        file.pushLittleInt(2, 2); file.pushLittleInt(62, 2); file.pushLittleInt(1, 4);
        file.pushLittleInt(ORIGIN + HEADER + labels[start], 8); file.pushLittleInt(64, 8); file.pushLittleInt(0, 8);
        file.pushLittleInt(0, 4); file.pushLittleInt(64, 2); file.pushLittleInt(56, 2); file.pushLittleInt(1, 2);
        file.pushLittleInt(0, 2); file.pushLittleInt(0, 2); file.pushLittleInt(0, 2);
        file.pushLittleInt(1, 4); file.pushLittleInt(5, 4);                             // une seule partie, lue et exécutée
        file.pushLittleInt(0, 8); file.pushLittleInt(ORIGIN, 8); file.pushLittleInt(ORIGIN, 8);
        file.pushLittleInt(size, 8); file.pushLittleInt(size + memory, 8); file.pushLittleInt(4096, 8);
        return file + code + texts;
    }
}
