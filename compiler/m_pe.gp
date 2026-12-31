// Range le code et les données d'un programme dans un fichier exécutable pour Windows, au format PE.
//
// Windows charge chaque partie au début d'une page. Il lit aussi la liste des fonctions dont le programme a besoin, bibliothèque par
// bibliothèque, et range leurs adresses là où on le lui demande, avant de le lancer.
import m_image;
import m_ir;
import m_machine;

private let ORIGIN = 0x400000;      // l'adresse où commence le programme : son code compte dessus, et Windows ne le mettra pas ailleurs
private let PAGE = 4096;
private let UNIT = 512;

// Des fonctions d'une même bibliothèque.
class Import {
    let library: string;
    let names: string[] = [];
    let slots: int;                 // le bloc où Windows range leurs adresses, une tous les 8 octets
}

// `hasWindow` : le programme ouvre une fenêtre ; Windows ne lui donne alors pas de terminal. `left` : la fonction qu'il appelle quand celle d'une
// bibliothèque fait une faute et ne s'en occupe pas elle-même. Il la trouve dans une table, en remontant d'un appel à l'autre jusqu'à ce programme.
// `placed` est prévenue dès que tout a sa place, avec l'adresse du premier octet de code.
method(int[]) windowsExecutable(
    m: Machine, starts: int[], blocks: DataBlock[], first: int, left: int, imports: Import[], hasWindow: bool, placed: (int) => void
) {
    let image = Image { machine: m, starts: starts, blocks: blocks, base: ORIGIN, unit: UNIT, page: PAGE, isSpread: true };
    let file = image.file;
    file.pushAll([0; UNIT * 2]);
    for (let i in imports) { blocks[i.slots].bytes.pushAll([0; 8]); }       // la fin de chaque liste
    let table = DataBlock { isFixed: true };
    table.bytes.pushAll([0; (imports.length + 1) * 20]);
    let texts = DataBlock { isFixed: true, align: 2 };
    let textAt = (t: string) => {
        let at = texts.bytes.length;
        texts.bytes.pushAll(t.toBytes() + [0]);
        if (texts.bytes.length % 2 != 0) { texts.bytes.push(0); }
        return at;
    };
    let libraries: int[] = [];
    let names: int[][] = [];
    for (let i in imports) {
        libraries.push(textAt(i.library));
        let all: int[] = [];
        for (let n in i.names) { let at = texts.bytes.length; texts.bytes.pushAll([0, 0]); textAt(n); all.push(at); }
        names.push(all);
    }
    // Tout le code du programme, comme s'il n'était qu'une fonction, puis ce qu'il faut en savoir : elle a de quoi répondre à une faute.
    let watch = DataBlock { isFixed: true };
    watch.bytes.pushAll([0; 12] + [9, 0, 0, 0] + [0; 4]);
    image.run([table, texts, watch]);
    placed(image.codeAddress);

    let distance = (b: DataBlock) => b.place - ORIGIN;
    for (let k, i in imports) {
        let slots = blocks[i.slots];
        let at = image.placeInFile(table) + k * 20;
        image.write(at + 12, distance(texts) + libraries[k], 4);
        image.write(at + 16, distance(slots), 4);
        for (let j, n in names[k]) { image.write(image.placeInFile(slots) + j * 8, distance(texts) + n, 8); }
    }

    let watched = [image.codeAddress - ORIGIN, image.codeAddress - ORIGIN + m.code.length, distance(watch) + 12];
    for (let i, x in watched) { image.write(image.placeInFile(watch) + i * 4, x, 4); }
    image.write(image.placeInFile(watch) + 16, image.codeAddress + starts[left] - ORIGIN, 4);

    let size = (n: int, unit: int) => (n + unit - 1) / unit * unit;
    align(file, UNIT);
    let carries = image.carriedSize > 0;                    // des fichiers emportés, qui viendront à la suite
    let head: int[] = [];
    let put = (n: int, size: int) => { head.pushLittleInt(n, size); };
    head.pushAll([0x4D, 0x5A] + [0; 58]);                   // « MZ », puis où commence le vrai début
    put(64, 4);
    put(0x4550, 4); put(0x8664, 2); put(if (carries) 4 else 3, 2);      // « PE », un processeur x86-64, trois ou quatre parties
    put(0, 4); put(0, 4); put(0, 4); put(240, 2);
    put(0x23, 2);                                           // toujours à la même adresse, exécutable, et au-delà de 2 Go si besoin
    put(0x20B, 2); put(0, 2);
    put(size(m.code.length, UNIT), 4); put(size(file.length - image.dataAt, UNIT), 4); put(0, 4);
    put(image.codeAddress + starts[first] - ORIGIN, 4); put(image.codeAddress - ORIGIN, 4);
    put(ORIGIN, 8); put(PAGE, 4); put(UNIT, 4);
    put(6, 2); put(0, 2); put(0, 2); put(0, 2); put(6, 2); put(0, 2); put(0, 4);        // à partir de Windows Vista
    put(size((if (carries) image.carriedAddress + image.carriedSize else image.end) - ORIGIN, PAGE), 4); put(UNIT * 2, 4); put(0, 4);
    put(if (hasWindow) 2 else 3, 2);
    put(0x8100, 2);                                         // rien à exécuter dans les données ; un terminal lui appartient en propre
    put(8 * 1024 * 1024, 8); put(65536, 8);                 // la pile, comme sous Linux
    put(1024 * 1024, 8); put(4096, 8); put(0, 4); put(16, 4);
    for (let i in 0..<16) {
        if (i == 1 && imports.length > 0) { put(distance(table), 4); put(table.bytes.length, 4); }
        else if (i == 3) { put(distance(watch), 4); put(12, 4); } else { put(0, 8); }
    }
    let part = (name: string, address: int, memory: int, from: int, to: int, rights: int) => {
        let bytes = name.toBytes();
        head.pushAll(bytes + [0; 8].slice(bytes.length));
        put(memory, 4); put(address - ORIGIN, 4); put(size(to - from, UNIT), 4); put(from, 4);
        put(0, 8); put(0, 4); put(rights, 4);
    };
    part(".rdata", image.fixedAddress, image.fixedEnd - image.fixedAt, image.fixedAt, image.codeAt, 0x40000040);
    part(".text", image.codeAddress, m.code.length, image.codeAt, image.dataAt, 0x60000020);
    part(".data", image.dataAddress, image.end - image.dataAddress, image.dataAt, file.length, 0xC0000040);
    if (carries) { part(".files", image.carriedAddress, image.carriedSize, file.length, file.length + image.carriedSize, 0x40000040); }
    for (let i, b in head) { file[i] = b; }
    return file;
}
