// Range le code et les données d'un programme dans un fichier exécutable pour Linux, au format ELF.
//
// Le fichier contient, à la suite, l'en-tête que lit Linux, ce qui ne change jamais, le code, puis ce qui peut changer. Linux donne à
// chacune de ces trois parties ses propres droits. Elles ne commencent pas à une nouvelle page du fichier : une page à cheval sur deux
// parties est simplement vue deux fois, à deux adresses.
import m_ir;
import m_x64;

private let ORIGIN = 0x400000;      // l'adresse où commence le programme
private let PAGE = 4096;
private let HEADER = 64 + 4 * 56;

private struct Part {
    flags: int;                     // 1 : exécuter, 2 : écrire, 4 : lire
    offset: int;                    // dans le fichier
    address: int;
    size: int;
    memory: int;                    // sa taille une fois chargée
}

private method align(o: int[], n: int) { while (o.length % n != 0) { o.push(0); } }

// `starts` : où commence chaque fonction dans le code, -1 si elle n'y est pas. `first` : celle par où commence le programme.
method(int[]) executable(m: Machine, starts: int[], blocks: DataBlock[], first: int) {
    let file = [0; HEADER];
    // Ce qui ne change jamais.
    for (let b in blocks) {
        if (!b.isFixed) { continue; }
        align(file, b.align);
        b.place = ORIGIN + file.length;
        file.pushAll(b.bytes);
    }
    align(file, 16);
    let codeAt = file.length;
    let codeAddress = ORIGIN + PAGE + codeAt;
    file.pushAll(m.code);
    align(file, 16);
    let dataAt = file.length;
    let dataAddress = ORIGIN + PAGE * 2 + dataAt;
    for (let b in blocks) {
        if (b.isFixed || b.empty > 0) { continue; }
        align(file, b.align);
        b.place = dataAddress + file.length - dataAt;
        file.pushAll(b.bytes);
    }
    var end = dataAddress + file.length - dataAt;
    for (let b in blocks) {                     // ce qui commence à zéro n'est pas dans le fichier
        if (b.empty == 0) { continue; }
        end = (end + 15) / 16 * 16;
        b.place = end;
        end += b.empty;
    }

    let write = (at: int, value: int, size: int) => { for (let i in 0..<size) { file[at + i] = value >> 8 * i & 0xFF; } };
    for (let h in m.holes) {
        let at = codeAt + h.at;
        if (h.block >= 0) { write(at, blocks[h.block].place + h.offset, 4); }
        else if (h.offset == 1) { write(at, starts[h.function] - h.at - 4, 4); }     // un appel : la distance à parcourir
        else { write(at, codeAddress + starts[h.function], 4); }
    }
    for (let b in blocks) {
        let from = if (b.isFixed) b.place - ORIGIN else b.place - dataAddress + dataAt;
        for (let l in b.links) { write(from + l.at, if (l.function >= 0) codeAddress + starts[l.function] else blocks[l.base].place, 8); }
    }

    let parts = [
        Part { flags: 4, offset: 0, address: ORIGIN, size: codeAt, memory: codeAt },
        Part { flags: 5, offset: codeAt, address: codeAddress, size: m.code.length, memory: m.code.length },
        Part { flags: 6, offset: dataAt, address: dataAddress, size: file.length - dataAt, memory: end - dataAddress },
    ];
    let head = [0x7F, 0x45, 0x4C, 0x46, 2, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0];      // « ELF », 64 bits
    head.pushLittleInt(2, 2); head.pushLittleInt(62, 2); head.pushLittleInt(1, 4);
    head.pushLittleInt(codeAddress + starts[first], 8);
    head.pushLittleInt(64, 8); head.pushLittleInt(0, 8); head.pushLittleInt(0, 4);
    for (let n in [64, 56, parts.length + 1, 0, 0, 0]) { head.pushLittleInt(n, 2); }
    for (let p in parts) {
        head.pushLittleInt(1, 4); head.pushLittleInt(p.flags, 4);
        for (let n in [p.offset, p.address, p.address, p.size, p.memory, PAGE]) { head.pushLittleInt(n, 8); }
    }
    // Aucune raison d'exécuter ce qui est sur la pile.
    head.pushLittleInt(0x6474E551, 4); head.pushLittleInt(6, 4);
    for (let n in [0, 0, 0, 0, 0, 16]) { head.pushLittleInt(n, 8); }
    for (let i, b in head) { file[i] = b; }
    return file;
}
