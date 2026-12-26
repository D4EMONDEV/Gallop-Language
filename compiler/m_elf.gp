// Range le code et les données d'un programme dans un fichier exécutable pour Linux, au format ELF.
//
// Le fichier contient, à la suite, l'en-tête que lit Linux, ce qui ne change jamais, le code, puis ce qui peut changer. Linux donne à
// chacune de ces trois parties ses propres droits. Elles ne commencent pas à une nouvelle page du fichier : une page à cheval sur deux
// parties est simplement vue deux fois, à deux adresses.
//
// Un programme qui se sert de bibliothèques déjà compilées est lancé par ld.so, un programme du système : il lit une petite table, charge la
// bibliothèque du C, et range l'adresse de quelques-unes de ses fonctions là où on le lui demande.
import m_ir;
import m_x64;

private let ORIGIN = 0x400000;      // l'adresse où commence le programme
private let PAGE = 4096;
let LOADER = "/lib64/ld-linux-x86-64.so.2";

private struct Part {
    kind: int = 1;                  // 1 : à charger, 2 : la table de ld.so, 3 : le chemin de ld.so, 0x6474E551 : les droits de la pile
    flags: int;                     // 1 : exécuter, 2 : écrire, 4 : lire
    offset: int;                    // dans le fichier
    address: int;
    size: int;
    memory: int;                    // sa taille une fois chargée
    align: int = PAGE;
}

// Ce que lit ld.so.
struct Linked {
    loader: DataBlock;              // son chemin
    table: DataBlock;
}

// Prépare ces blocs, pour que ld.so range dans `slots` l'adresse de chacun de ces noms, qu'il trouve dans ces bibliothèques. `add` ajoute un
// bloc à l'exécutable et donne son numéro.
method(Linked) linked(names: string[], libraries: string[], slots: int, add: (DataBlock) => int) {
    let loader = DataBlock { isFixed: true };
    loader.bytes.pushAll(LOADER.toBytes() + [0]);
    let texts = DataBlock { isFixed: true };
    texts.bytes.push(0);
    let textAt = (t: string) => {
        let at = texts.bytes.length;
        texts.bytes.pushAll(t.toBytes() + [0]);
        return at;
    };
    let symbols = DataBlock { isFixed: true };
    symbols.bytes.pushAll([0; 24]);
    let requests = DataBlock { isFixed: true };
    let requestsOf = requests.bytes;
    for (let i, n in names) {
        symbols.bytes.pushLittleInt(textAt(n), 4);
        symbols.bytes.pushLittleInt(0x10, 4);                   // un nom que tous peuvent voir, défini ailleurs
        symbols.bytes.pushAll([0; 16]);
        requests.links.push(Link { at: i * 24, base: slots, offset: i * 8 });
        requestsOf.pushLittleInt(0, 8); requestsOf.pushLittleInt(i + 1 << 32 | 6, 8); requestsOf.pushLittleInt(0, 8);
    }
    // De quoi chercher un nom dans ce programme : il n'en offre aucun.
    let search = DataBlock { isFixed: true };
    search.bytes.pushLittleInt(1, 4); search.bytes.pushLittleInt(names.length + 1, 4);
    search.bytes.pushAll([0; (names.length + 2) * 4]);
    let table = DataBlock { };
    let entry = (kind: int, value: int) => { table.bytes.pushLittleInt(kind, 8); table.bytes.pushLittleInt(value, 8); };
    let entryAt = (kind: int, block: DataBlock) => {
        table.links.push(Link { at: table.bytes.length + 8, base: add(block) });
        entry(kind, 0);
    };
    for (let l in libraries) { entry(1, textAt(l)); }
    entryAt(4, search); entryAt(5, texts); entryAt(6, symbols); entry(10, texts.bytes.length); entry(11, 24);
    entryAt(7, requests); entry(8, requestsOf.length); entry(9, 24);
    entry(21, 0);                                               // gdb y retrouve les bibliothèques
    entry(0, 0);
    add(loader);
    add(table);
    return Linked { loader: loader, table: table };
}

private method align(o: int[], n: int) { while (o.length % n != 0) { o.push(0); } }

// `starts` : où commence chaque fonction dans le code, -1 si elle n'y est pas. `first` : celle par où commence le programme.
method(int[]) executable(m: Machine, starts: int[], blocks: DataBlock[], first: int, linked: Linked?) {
    let file = [0; 64 + 56 * (if (linked != null) 6 else 4)];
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
        for (let l in b.links) { write(from + l.at, if (l.function >= 0) codeAddress + starts[l.function] else blocks[l.base].place + l.offset, 8); }
    }

    let parts = [
        Part { flags: 4, offset: 0, address: ORIGIN, size: codeAt, memory: codeAt },
        Part { flags: 5, offset: codeAt, address: codeAddress, size: m.code.length, memory: m.code.length },
        Part { flags: 6, offset: dataAt, address: dataAddress, size: file.length - dataAt, memory: end - dataAddress },
        // Aucune raison d'exécuter ce qui est sur la pile.
        Part { kind: 0x6474E551, flags: 6, offset: 0, address: 0, size: 0, memory: 0, align: 16 },
    ];
    if (linked != null) {
        let loader = linked.loader; let table = linked.table;
        let size = table.bytes.length;
        parts.insert(0, Part { kind: 3, flags: 4, offset: loader.place - ORIGIN, address: loader.place, size: loader.bytes.length, memory: loader.bytes.length, align: 1 });
        parts.push(Part { kind: 2, flags: 6, offset: table.place - dataAddress + dataAt, address: table.place, size: size, memory: size, align: 8 });
    }
    let head = [0x7F, 0x45, 0x4C, 0x46, 2, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0];      // « ELF », 64 bits
    head.pushLittleInt(2, 2); head.pushLittleInt(62, 2); head.pushLittleInt(1, 4);
    head.pushLittleInt(codeAddress + starts[first], 8);
    head.pushLittleInt(64, 8); head.pushLittleInt(0, 8); head.pushLittleInt(0, 4);
    for (let n in [64, 56, parts.length, 0, 0, 0]) { head.pushLittleInt(n, 2); }
    for (let p in parts) {
        head.pushLittleInt(p.kind, 4); head.pushLittleInt(p.flags, 4);
        for (let n in [p.offset, p.address, p.address, p.size, p.memory, p.align]) { head.pushLittleInt(n, 8); }
    }
    for (let i, b in head) { file[i] = b; }
    return file;
}
