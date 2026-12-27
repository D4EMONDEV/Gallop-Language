// --- Octets rangés serrés ------------------------------------------------------------------------------------
// Un int[] dont le compilateur sait qu'il ne contient que des octets n'en prend qu'un par nombre : voir compiler/bytes.gp. Ces méthodes font alors
// ce que font readInt, addWhole, textOfBytes et les autres pour un tableau ordinaire. Il n'y a plus rien à vérifier dans ce qu'il contient.

private method(int) packedInt(list: int, at: int, size: int, isLittle: bool, where: string) {
    checkWidth(size, where);
    checkSpan(list, at, size, where);
    let from = peek(list + 32) + at;
    if (isLittle && size == 8) { return peek(from); }
    if (isLittle && size == 4) { return peek4(from) & 0xFFFFFFFF; }
    var n = 0;
    for (let i in 0..<size) { n = n << 8 | peek1(from + (if (isLittle) size - 1 - i else i)); }
    return n;
}

private method(double) packedReal(list: int, at: int, size: int, isLittle: bool, where: string) {
    checkRealWidth(size, where);
    let bits = packedInt(list, at, size, isLittle, where);
    return if (size == 8) realOf(bits) else shortRealOf(bits);
}

private method addPacked(list: int, n: int, size: int, isLittle: bool, where: string) {
    checkFits(n, size, where);
    let length = peek(list + 16);
    if (length + size > peek(list + 24)) { widenList(list, size, 1); }
    let to = peek(list + 32) + length;
    for (let i in 0..<size) { poke1(to + i, n >> 8 * (if (isLittle) i else size - 1 - i) & 0xFF); }
    poke(list + 16, length + size);
}

private method addPackedReal(list: int, x: double, size: int, isLittle: bool, where: string) {
    addPacked(list, bitsFor(x, size, where), size, isLittle, where);
}

private method(int) packedToText(list: int) { return wholeText(peek(list + 32), peek(list + 16)); }

private method(int) packedOf(s: int, type: int) {
    let list = newList(type, peek(s + 16), 1);
    copyWords(peek(list + 32), s + 40, peek(s + 16));
    return list;
}

private method(bool) savePacked(path: int, list: int, isAppend: bool) { return saveBytesAt(path, peek(list + 32), peek(list + 16), isAppend); }

private method(int) filePacked(path: int, from: int, count: int, type: int, where: string) {
    let file = openPart(path, from, count, where);
    if (file < 0) { return 0; }
    let list = newRoomyList(type, min(max(sizeOfOpen(file) - from, 0), count), 1);
    var left = count;
    var got = 1;
    while (got != 0 && left > 0) {
        if (peek(list + 16) == peek(list + 24)) {           // presque toujours la fin : inutile de l'agrandir pour rien
            let more = openText(16384);
            got = readPart(file, more, min(left, 16384));
            if (got <= 0) { break; }
            widenList(list, got, 1);
            copyWords(peek(list + 32) + peek(list + 16), more, got);
        } else {
            got = readPart(file, peek(list + 32) + peek(list + 16), min(left, peek(list + 24) - peek(list + 16)));
            if (got < 0) { break; }
        }
        poke(list + 16, peek(list + 16) + got);
        left -= got;
    }
    closeFile(file);
    if (got >= 0) { return list; }
    release(list);
    return 0;
}

private method(int) insidePacked(file: int, from: int, count: int, type: int, where: string) {
    checkPart(from, count, where);
    let size = min(max(peek(file + 16) - from, 0), count);
    let list = newList(type, size, 1);
    copyWords(peek(list + 32), peek(file + 8) + from, size);
    return list;
}
