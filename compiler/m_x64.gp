// Les instructions d'un processeur x86-64, écrites octet par octet.
import m_machine;

let RAX = 0; let RCX = 1; let RDX = 2; let RBX = 3; let RSP = 4; let RBP = 5; let RSI = 6; let RDI = 7;
let R8 = 8; let R9 = 9; let R10 = 10; let R11 = 11; let R12 = 12; let R13 = 13; let R14 = 14; let R15 = 15;

// Sous Windows, dans un programme qui lance des tâches : ce registre donne le début de ce qui appartient à celle en cours.
let OWNER = R15;
// Windows laisse à chaque fil, en gs:0x28, une place où le programme garde ce qu'il veut : l'adresse que contient OWNER.
let OWNER_TO_THREAD = [0x65, 0x4C, 0x89, 0x3C, 0x25, 0x28, 0, 0, 0];
private let THREAD_TO_OWNER = [0x65, 0x4C, 0x8B, 0x3C, 0x25, 0x28, 0, 0, 0];

let CALL = 1;                           // Hole.kind
let SMALL_LOOP = 200;                   // en octets, avant de raccourcir les sauts

let WINDOWS = [RCX, RDX, R8, R9];       // les arguments d'une fonction de Windows ; les suivants vont sur la pile

method(Cpu) x64Cpu() {
    return Cpu {
        split: 16,
        wholes: [RAX, RCX, RDX, RSI, RDI, R8, R9, RBX, RBP, R12, R13, R14, R15],
        reals: [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13],
        kept: [RBX, RBP, R12, R13, R14, R15],
        given: [RDI, RSI, RDX, RCX, R8, R9],
        asked: -1,
        system: [RAX, RDI, RSI, RDX, R10, R8, R9],
        spare: R11,
        other: R10,
        realSpare: 15,
        stack: RSP,
        frame: RBP,
        returnRoom: 8,
        byDivision: [RAX, RDX],
        byShift: [RCX],
        byCopy: [RCX, RSI, RDI, RAX],
        bySystem: [RAX, RCX, RDX, RSI, RDI, R8, R9]
    };
}

// Windows se sert lui-même de gs : ce qui appartient à la tâche est alors donné par OWNER.
class X64 extends Machine {
    // La fonction en cours.
    private var labels: int[] = [];     // l'endroit de chaque étiquette
    private var ranks: int[] = [];      // le nombre de sauts écrits avant elle
    private var jumps: Hole[] = [];
    private var firstHole: int = 0;
    private var start: int = 0;

    // Un appel attend la distance à parcourir ; le reste, l'adresse elle-même.
    override method(int) filled(h: Hole, old: int, address: int, here: int) { return if (h.kind == CALL) address - here - 4 else address; }
    override method pad() { while (code.length % 16 != 0) { byte(0xCC); } }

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
        let isOwned = m.isLocal && hasOwner;
        if (m.isLocal && !isOwned && op != 0x8D) { code.push(0x65); }       // l'adresse part de gs, propre à chaque fil
        rex(prefix, isWide, reg, max(m.index, 0), if (isOwned) OWNER else max(m.base, 0), isByte && reg >= 4);
        opcode(op);
        let r = (reg & 7) << 3;
        let sib = (if (m.scale == 8) 0xC0 else if (m.scale == 4) 0x80 else if (m.scale == 2) 0x40 else 0) | (if (m.index >= 0) m.index & 7 else 4) << 3;
        if (isOwned) {
            code.push((if (m.index >= 0) 0x84 else 0x80 | OWNER & 7) | r);
            if (m.index >= 0) { code.push(sib | OWNER & 7); }
            if (m.block >= 0) { holes.push(Hole { at: code.length, block: m.block, offset: m.offset, isLocal: true }); four(0); } else { four(m.offset); }
            return;
        }
        if (m.base < 0) {               // un bloc, ou un nombre : son adresse tient sur 4 octets
            code.push(0x04 | r);
            code.push(sib | 5);
            if (m.block >= 0) { holes.push(Hole { at: code.length, block: m.block, offset: m.offset, isLocal: m.isLocal }); four(0); } else { four(m.offset); }
            return;
        }
        let isShort = m.offset >= -128 && m.offset < 128;
        let mode = if (m.offset == 0 && (m.base & 7) != RBP) 0 else if (isShort) 0x40 else 0x80;
        if (m.index >= 0 || (m.base & 7) == RSP) { code.push(mode | 0x04 | r); code.push(sib | m.base & 7); }
        else { code.push(mode | r | m.base & 7); }
        if (mode == 0x40) { code.push(m.offset & 0xFF); } else if (mode == 0x80) { four(m.offset); }
    }

    // --- Entiers ---

    override method move(to: int, from: int) { if (to != from) { pair(0, true, 0x89, from, to, false); } }

    method moveHalf(to: int, from: int) { pair(0, false, 0x89, from, to, false); }

    override method set(to: int, n: int) {
        if (n == 0) { pair(0, false, 0x31, to, to, false); }
        else { setKeeping(to, n); }
    }
    // Sans toucher au résultat de la dernière comparaison.
    method setKeeping(to: int, n: int) {
        if (n >= 0 && n <= 0xFFFFFFFF) { rex(0, false, 0, 0, to, false); code.push(0xB8 | to & 7); four(n); }
        else if (n >= -0x80000000 && n < 0) { pair(0, true, 0xC7, 0, to, false); four(n); }
        else { rex(0, true, 0, 0, to, false); code.push(0xB8 | to & 7); eight(n); }
    }

    override method load(to: int, m: Memory, size: int) {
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
    override method store(m: Memory, from: int, size: int) {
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
        if (m.isLocal && hasOwner) { at(0, true, 0x8D, to, m, false); return; }
        if (m.block >= 0 && m.index < 0) {
            rex(0, false, 0, 0, to, false); code.push(0xB8 | to & 7);
            holes.push(Hole { at: code.length, block: m.block, offset: m.offset, isLocal: m.isLocal });
            four(0);
        } else { at(0, true, 0x8D, to, m, false); }
        if (m.isLocal) { at(0, true, 0x03, to, Memory { isLocal: true }, false); }        // au début de ce qui lui appartient : sa propre adresse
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
    // Échange ce registre et la mémoire, sans qu'un autre fil passe entre les deux.
    method exchange(m: Memory, r: int) { at(0, false, 0x87, r, m, false); }
    method addTogether(m: Memory, from: int) { at(0xF0, true, 0x01, from, m, false); }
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

    private method(int) kindOf(size: int) { return if (size == 4) 0xF3 else if (size == 16) 0x66 else 0xF2; }        // 16 : deux à la fois

    override method moveReal(to: int, from: int) { if (to != from) { pair(0, false, 0x0F28, to, from, false); } }
    override method loadReal(to: int, m: Memory, size: int) { at(kindOf(size), false, 0x0F10, to, m, false); }
    override method storeReal(m: Memory, from: int, size: int) { at(kindOf(size), false, 0x0F11, from, m, false); }
    // sqrt 0x51, add 0x58, mul 0x59, sub 0x5C, div 0x5E
    method applyReal(op: int, to: int, from: int, size: int) { pair(kindOf(size), false, 0x0F00 | op, to, from, false); }
    method applyRealFrom(op: int, to: int, m: Memory, size: int) { at(kindOf(size), false, 0x0F00 | op, to, m, false); }
    method compareReal(a: int, b: int, size: int) { pair(if (size == 4) 0 else 0x66, false, 0x0F2E, a, b, false); }
    method compareRealFrom(a: int, m: Memory, size: int) { at(if (size == 4) 0 else 0x66, false, 0x0F2E, a, m, false); }
    // De même avec deux entiers : décalés de n bits, 6 vers la gauche et 2 vers la droite ; le second, copié à la place du premier.
    method topBits(to: int, from: int) { pair(0x66, false, 0x0FD7, to, from, false); }              // celui du haut de chacun des 16 octets
    method shiftPair(kind: int, r: int, n: int) { pair(0x66, false, 0x0F73, kind, r, false); code.push(n); }
    method second(to: int, from: int) { pair(0x66, false, 0x0F70, to, from, false); code.push(0xEE); }
    // and 0x54, xor 0x57 : sur les bits du registre entier ; m est à un multiple de 16
    method applyBits(op: int, to: int, m: Memory) { at(0, false, 0x0F00 | op, to, m, false); }
    method exclusiveReal(to: int, from: int) { pair(0, false, 0x0F57, to, from, false); }
    method toReal(to: int, from: int, size: int) { pair(kindOf(size), true, 0x0F2A, to, from, false); }
    method toWhole(to: int, from: int, size: int) { pair(kindOf(size), true, 0x0F2C, to, from, false); }
    method resize(to: int, from: int, size: int) { pair(kindOf(size), false, 0x0F5A, to, from, false); }
    method bitsToReal(to: int, from: int) { pair(0x66, true, 0x0F6E, to, from, false); }
    method realToBits(to: int, from: int) { pair(0x66, true, 0x0F7E, from, to, false); }

    // --- Sauts et appels ---

    method openFunction(count: int) { labels = [-1; count]; ranks = [0; count]; jumps = []; firstHole = holes.length; start = code.length; }
    method(int) label() { labels.push(-1); ranks.push(0); return labels.length - 1; }
    method place(label: int) { labels[label] = code.length; ranks[label] = jumps.length; }
    method jump(label: int) { code.push(0xE9); jumps.push(Hole { at: code.length, label: label }); four(0); }
    method jumpIf(condition: int, label: int) { code.push(0x0F); code.push(0x80 | condition); jumps.push(Hole { at: code.length, label: label }); four(0); }
    // Écrit les distances. `isShorter` : un saut qui ne va pas loin tient sur deux octets, et la suite se rapproche. Les petites boucles, elles,
    // commencent à une adresse multiple de LOOP : leur vitesse ne dépend alors plus de ce qui les précède dans l'exécutable.
    method finish(isShorter: bool) {
        if (isShorter && jumps.length > 0) { settle(); return; }
        for (let h in jumps) { fill(h.at, labels[h.label] - h.at - 4); }
    }

    private method settle() {
        let count = jumps.length;
        let heads = loopHeads();
        let headsBefore = (at: int) => { var n = 0; while (n < heads.length && heads[n] <= at) { n++; } return n; };
        let around = jumps.map(h => abs(headsBefore(labels[h.label]) - headsBefore(h.at)));       // les débuts de boucle que ce saut traverse
        let isShort = [false; count];
        let gone = [0; count + 1];          // les octets retirés avant chaque saut
        var isChanged = true;
        while (isChanged) {                 // chaque saut raccourci en rapproche d'autres
            isChanged = false;
            for (let i, h in jumps) {
                gone[i + 1] = gone[i] + (if (isShort[i]) saving(h) else 0);
                if (isShort[i]) { continue; }
                let far = labels[h.label] - gone[ranks[h.label]] - (h.at + 4 - gone[i]);
                if (abs(far) <= 120 - around[i] * (LOOP - 1)) { isShort[i] = true; isChanged = true; }
            }
        }
        // Ce qu'il faut ajouter devant chaque boucle, puis la nouvelle place de chaque étiquette.
        let pads: int[] = [];
        var added = 0;
        var k = 0;
        for (let at in heads) {
            while (k < count && jumps[k].at < at) { k++; }
            let place = at - gone[k] + added;
            var size = 0;
            for (let i in k..<count) { if (labels[jumps[i].label] == at) { size = jumps[i].at + 4 - gone[i + 1] - at + gone[k]; } }
            // Déjà lue en aussi peu de morceaux que possible, ou trop longue pour que cela compte ? Ajouter quelque chose devant ne ferait que
            // retarder chaque arrivée.
            let isFine = size > 2 * LOOP || (place % LOOP + size + LOOP - 1) / LOOP == (size + LOOP - 1) / LOOP;
            pads.push(if (isFine) 0 else -place & LOOP - 1);
            added += pads.last();
        }
        for (let l, at in labels) {
            if (at < 0) { continue; }
            labels[l] = at - gone[ranks[l]];
            for (let n in 0..<headsBefore(at)) { labels[l] += pads[n]; }
        }
        rewrite(isShort, heads, pads);
    }

    // Réécrit la fonction, avec ses sauts raccourcis et ses boucles à leur place.
    private method rewrite(isShort: bool[], heads: int[], pads: int[]) {
        let old = code.slice(start);
        while (code.length > start) { code.pop(); }
        var from = start;                   // ce qui est avant est déjà réécrit
        var hole = firstHole;
        var head = 0;
        let copy = (end: int) => {
            while (from < end || head < heads.length && heads[head] == from) {
                if (head < heads.length && heads[head] == from) { idle(pads[head]); head++; continue; }
                let stop = if (head < heads.length) min(heads[head], end) else end;
                while (hole < holes.length && holes[hole].at < stop) { holes[hole].at += code.length - from; hole++; }
                code.pushAll(old.slice(from - start, stop - start));
                from = stop;
            }
        };
        for (let i, h in jumps) {
            let last = old[h.at - 1 - start];
            let isAlways = last == 0xE9;
            copy(h.at - (if (isAlways) 1 else 2));
            if (isShort[i]) {
                code.push(if (isAlways) 0xEB else 0x70 | last & 15);
                code.push(labels[h.label] - code.length - 1 & 0xFF);
            } else {
                if (!isAlways) { code.push(0x0F); }
                code.push(last);
                four(labels[h.label] - code.length - 4);
            }
            from = h.at + 4;
        }
        copy(start + old.length);
    }
    private method(int) saving(h: Hole) { return if (code[h.at - 1] == 0xE9) 3 else 4; }

    // Où commencent les petites boucles qui n'en contiennent pas d'autre et n'appellent rien, dans l'ordre : un saut en arrière y ramène. Un morceau
    // écrit à l'écart de sa boucle y revient aussi par un saut en arrière, mais au milieu.
    private method(int[]) loopHeads() {
        let back = jumps.filter(h => labels[h.label] <= h.at);
        let found: int[] = [];
        for (let h in back) {
            let top = labels[h.label];
            if (h.at - top > SMALL_LOOP || found.contains(top)) { continue; }
            let isOther = (o: Hole) => {
                let t = labels[o.label];
                return o.at < h.at && o.at >= top && t != top;      // dans celle-ci, ou autour de l'endroit où l'on revient
            };
            if (!back.any(isOther) && !hasCall(top, h.at)) { found.push(top); }
        }
        found.sort();
        return found;
    }

    // Y a-t-il un appel entre ces deux endroits ? `holes` est dans l'ordre et contient aussi ceux des fonctions déjà écrites : on part de la fin.
    private method(bool) hasCall(from: int, to: int) {
        for (let i in holes.length - 1..0 by -1) {
            let h = holes[i];
            if (h.at <= from) { return false; }
            if (h.function >= 0 && h.at < to) { return true; }
        }
        return false;
    }

    // Autant d'octets qui ne font rien, en aussi peu d'instructions que possible.
    private method idle(size: int) {
        for (var left = size; left > 0; left -= 9) {
            code.pushAll(match (min(left, 9)) {
                1 => [0x90];
                2 => [0x66, 0x90];
                3 => [0x0F, 0x1F, 0];
                4 => [0x0F, 0x1F, 0x40, 0];
                5 => [0x0F, 0x1F, 0x44, 0, 0];
                6 => [0x66, 0x0F, 0x1F, 0x44, 0, 0];
                7 => [0x0F, 0x1F, 0x80, 0, 0, 0, 0];
                8 => [0x0F, 0x1F, 0x84, 0, 0, 0, 0, 0];
                else => [0x66, 0x0F, 0x1F, 0x84, 0, 0, 0, 0, 0];
            });
        }
    }
    method call(number: int) { call(number, 0); }
    method call(number: int, site: int) { code.push(0xE8); holes.push(Hole { at: code.length, function: number, kind: CALL, site: site, depth: depth }); four(0); }
    method callAt(r: int) { pair(0, false, 0xFF, 2, r, false); }
    method leave() { code.push(0xC3); }

    // Sous Windows, une fonction appelée par une bibliothèque retrouve ce qui appartient à sa tâche. Un fil que la bibliothèque a lancé elle-même n'a
    // rien à lui : il prend ce qui est au programme.
    method findOwner() {
        code.pushAll(THREAD_TO_OWNER);
        pair(0, true, 0x85, OWNER, OWNER, false);
        let jump = code.length;
        code.pushAll([0x75, 0]);
        address(OWNER, Memory { block: 0 });
        code[jump + 1] = code.length - jump - 2;
    }
    method system() { code.push(0x0F); code.push(0x05); }
    method stop() { code.push(0x0F); code.push(0x0B); }
    method raw(bytes: int[]) { code.pushAll(bytes); }

    // --- Le début d'un programme ---

    override method begin(function: int) {
        raw([0x48, 0x89, 0xE7, 0x48, 0x83, 0xE4, 0xF0]);        // rdi = rsp, puis rsp devient un multiple de 16
        call(function);
    }
    // Comme le font les programmes du compilateur C. La suite reçoit le nombre d'arguments dans rdi et leur liste dans rsi, à 8 octets de ce que
    // Linux a donné.
    override method beginWithC(starter: Memory, function: int) {
        raw([0x31, 0xED, 0x49, 0x89, 0xD1, 0x5E, 0x48, 0x89, 0xE2]);    // rbp = 0, r9 = rdx, rsi = le nombre d'arguments, rdx = leur liste
        raw([0x48, 0x83, 0xE4, 0xF0, 0x50, 0x54]);                      // la pile devient un multiple de 16, et son adresse est le septième argument
        raw([0x45, 0x31, 0xC0, 0x31, 0xC9]);                            // r8 = 0, rcx = 0 : rien à lancer avant ni après
        raw([0x48, 0x8D, 0x3D, 8, 0, 0, 0]);                            // rdi = la suite, 8 octets après cette instruction
        raw([0xFF, 0x14, 0x25]);                                        // appelle __libc_start_main
        holes.push(Hole { at: code.length, block: starter.block, offset: starter.offset });
        four(0);
        byte(0xF4);
        raw([0x48, 0x8D, 0x7E, 0xF8, 0x48, 0x83, 0xEC, 8]);             // rdi = rsi - 8, et rsp redevient un multiple de 16
        call(function);
    }
    override method openLocals(first: int) {            // gs = ce bloc
        raw([0xB8, 158, 0, 0, 0, 0xBF, 1, 0x10, 0, 0, 0xBE]);           // arch_prctl
        holes.push(Hole { at: code.length, block: first });
        four(0);
        system();
    }
    override method spawn() {
        raw([0x49, 0x89, 0xD1, 0x48, 0x89, 0xCA, 0x49, 0x89, 0xF2, 0x48, 0x89, 0xFE]);  // r9 = rdx, rdx = rcx, r10 = rsi, rsi = rdi
        raw([0xBF, 0, 0x0F, 0x25, 0, 0xB8, 56, 0, 0, 0, 0x0F, 5]);      // clone, avec toute la mémoire et les fichiers en commun
        raw([0x48, 0x85, 0xC0, 0x74, 1, 0xC3]);                         // celui qui l'a lancé repart avec son numéro
        raw([0x31, 0xED, 0x48, 0x89, 0xD7, 0x4D, 0x89, 0xC4, 0x41, 0xFF, 0xD1]);        // le fil : r12 = r8, puis r9(rdx)
        raw([0x48, 0x85, 0xC0, 0x74, 13, 0x48, 0x89, 0xC7, 0x4C, 0x89, 0xE6, 0xB8, 11, 0, 0, 0, 0x0F, 5]);      // munmap(rax, r12)
        raw([0x31, 0xFF, 0xB8, 60, 0, 0, 0, 0x0F, 5]);                  // et ce fil s'arrête
    }

    method fill(at: int, value: int) { for (let i in 0..<4) { code[at + i] = value >> 8 * i & 0xFF; } }
}

private method(string) written(action: (X64) => void) {
    let m = X64 { };
    action(m);
    return m.code.map(b => b.toHex(2)).join(" ");
}

test "écrit les instructions comme les attend le processeur" {
    check(written(m => m.move(RAX, RDI)) == "48 89 f8");
    check(written(m => m.move(R12, RSI)) == "49 89 f4");
    check(written(m => m.moveHalf(RAX, RDI)) == "89 f8" && written(m => m.moveHalf(R12, R12)) == "45 89 e4");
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

test "calcule deux nombres à la fois" {
    check(written(m => m.applyReal(0x58, 1, 9, 16)) == "66 41 0f 58 c9");
    check(written(m => m.applyReal(0xD4, 2, 12, 16)) == "66 41 0f d4 d4");
    check(written(m => m.applyReal(0x14, 8, 14, 16)) == "66 45 0f 14 c6");
    check(written(m => m.loadReal(10, Memory { base: RSI, index: RDI, scale: 8, offset: 16 }, 16)) == "66 44 0f 10 54 fe 10");
    check(written(m => m.storeReal(Memory { base: R11, index: R8, scale: 8 }, 3, 16)) == "66 43 0f 11 1c c3");
    check(written(m => m.topBits(11, 2)) == "66 44 0f d7 da");
    check(written(m => m.topBits(1, 15)) == "66 41 0f d7 cf");
    check(written(m => m.shiftPair(6, 9, 3)) == "66 41 0f 73 f1 03");
    check(written(m => m.shiftPair(2, 2, 63)) == "66 0f 73 d2 3f");
    check(written(m => m.second(15, 9)) == "66 45 0f 70 f9 ee");
}

test "atteint ce qui appartient à la tâche en cours" {
    let own = Memory { block: 0, offset: 8, isLocal: true };
    check(written(m => m.load(RAX, own, 8)) == "65 48 8b 04 25 00 00 00 00");
    check(written(m => m.storeReal(own, 9, 8)) == "65 f2 44 0f 11 0c 25 00 00 00 00");
    check(written(m => m.load(RCX, own with { index: R9, scale: 8 }, 4)) == "65 42 8b 0c cd 00 00 00 00");
    check(written(m => m.address(RDI, own)) == "bf 00 00 00 00 65 48 03 3c 25 00 00 00 00");
    check(written(m => m.address(RDI, own with { index: RDI })) == "48 8d 3c 3d 00 00 00 00 65 48 03 3c 25 00 00 00 00");
    check(written(m => m.exchange(Memory { base: RBX }, R11)) == "44 87 1b");
    check(written(m => m.addTogether(Memory { base: RBX }, R11)) == "f0 4c 01 1b");
}

test "sous Windows, un registre désigne la tâche en cours" {
    let own = Memory { block: 0, offset: 8, isLocal: true };
    let written = (action: (X64) => void) => { let m = X64 { hasOwner: true }; action(m); return m.code.map(b => b.toHex(2)).join(" "); };
    check(written(m => m.load(RAX, own, 8)) == "49 8b 87 00 00 00 00");
    check(written(m => m.address(RDI, own)) == "49 8d bf 00 00 00 00");
}
