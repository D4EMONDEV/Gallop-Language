// Essai : un exécutable qui appelle des bibliothèques déjà installées, sans compilateur C ni éditeur de liens.
let ORIGIN = 0x400000;

private method align(o: int[], n: int) { while (o.length % n != 0) { o.push(0); } }
private method word(o: int[], n: int) { o.pushLittleInt(n, 8); }

method(int) main(args: string[]) {
    let libraries = ["libSDL3.so.0", "libz.so.1", "libc.so.6"];
    let names = ["SDL_GetVersion", "zlibVersion", "printf", "exit"];
    let texts: int[] = [0];
    let textAt = (t: string) => { let at = texts.length; texts.pushAll(t.toBytes()); texts.push(0); return at; };
    let libraryAt = libraries.map(l => textAt(l));
    let nameAt = names.map(n => textAt(n));
    let formatAt = textAt("SDL %d, zlib %s, sans compilateur C\n");
    let loaderAt = textAt("/lib64/ld-linux-x86-64.so.2");

    let o: int[] = [0; 64 + 3 * 56];                            // l'en-tête, écrit à la fin
    let textsAt = o.length; o.pushAll(texts); align(o, 8);
    let symbolsAt = o.length; for (let i in 0..<24) { o.push(0); }
    for (let n in nameAt) { o.pushLittleInt(n, 4); o.push(0x12); o.push(0); o.pushLittleInt(0, 2); word(o, 0); word(o, 0); }
    let hashAt = o.length; o.pushLittleInt(1, 4); o.pushLittleInt(names.length + 1, 4); for (let i in 0..names.length + 1) { o.pushLittleInt(0, 4); }
    align(o, 8);
    let slotsAt = o.length; for (let n in names) { word(o, 0); }     // ld.so y écrit l'adresse de chaque fonction
    let relocationsAt = o.length;
    for (let i, n in names) { word(o, ORIGIN + slotsAt + 8 * i); o.pushLittleInt(6, 4); o.pushLittleInt(i + 1, 4); word(o, 0); }
    let dynamicAt = o.length;
    let entry = (tag: int, value: int) => { word(o, tag); word(o, value); };
    for (let l in libraryAt) { entry(1, l); }
    entry(4, ORIGIN + hashAt); entry(5, ORIGIN + textsAt); entry(6, ORIGIN + symbolsAt); entry(10, texts.length); entry(11, 24);
    entry(7, ORIGIN + relocationsAt); entry(8, 24 * names.length); entry(9, 24); entry(24, 0); entry(0, 0);
    let dynamicSize = o.length - dynamicAt;

    let start = o.length;
    let call = (i: int) => { o.push(0xFF); o.push(0x15); let from = o.length + 4; o.pushLittleInt(slotsAt + 8 * i - from & 0xFFFFFFFF, 4); };
    o.pushAll([0x48, 0x83, 0xE4, 0xF0]);                        // and rsp, -16
    call(0); o.pushAll([0x89, 0xC3]);                           // ebx = version de SDL
    call(1); o.pushAll([0x48, 0x89, 0xC2, 0x89, 0xDE]);         // rdx = texte de zlib, esi = ebx
    o.pushAll([0x48, 0xC7, 0xC7]); o.pushLittleInt(ORIGIN + textsAt + formatAt, 4);
    o.pushAll([0x31, 0xC0]); call(2); o.pushAll([0x31, 0xFF]); call(3);

    let head = [0x7F, 0x45, 0x4C, 0x46, 2, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0];
    head.pushLittleInt(2, 2); head.pushLittleInt(62, 2); head.pushLittleInt(1, 4); word(head, ORIGIN + start); word(head, 64); word(head, 0);
    for (let n in [0]) { head.pushLittleInt(n, 4); } for (let n in [64, 56, 3, 0, 0, 0]) { head.pushLittleInt(n, 2); }
    let part = (kind: int, flags: int, at: int, size: int, room: int) => {
        head.pushLittleInt(kind, 4); head.pushLittleInt(flags, 4); word(head, at); word(head, ORIGIN + at); word(head, ORIGIN + at); word(head, size); word(head, size); word(head, room);
    };
    part(3, 4, textsAt + loaderAt, 28, 1);
    part(1, 7, 0, o.length, 4096);
    part(2, 6, dynamicAt, dynamicSize, 8);
    for (let i, b in head) { o[i] = b; }
    writeBytes(args[0], o);
    println("${args[0]} : ${o.length} octets");
    return runProgram("chmod", ["755", args[0]]) ?? 1;
}
