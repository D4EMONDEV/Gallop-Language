// --- Lire un fichier au fur et à mesure -----------------------------------------------------------------------
// « for (let l in readLines(chemin)!) » ne garde du fichier que le morceau où il en est, si le fichier est gros. Le programme ne doit pas s'en
// apercevoir : la boucle voit le fichier tel qu'il était en l'ouvrant. Avant d'écrire dans un fichier ou de lancer un autre programme, tout ce qui
// reste à lire est donc lu : voir loadReaders. Une autre tâche peut s'en charger ; chaque lecture a pour cela son verrou.

private let READER_NEXT = 0;                // toutes les lectures en cours, depuis Shared.readers
private let READER_GATE = 8;
private let READER_FILE = 16;               // -1 : il n'y a plus rien à y lire
private let READER_LIST = 24;               // le morceau que la boucle parcourt
private let READER_WIDTH = 32;              // 0 : des lignes ; sinon des octets, qui occupent chacun cette place
private let READER_LEFT = 40;               // ce qu'il reste à lire, d'après sa taille au départ
private let READER_BUFFER = 48;
private let READER_ROOM = 56;
private let READER_START = 64;              // ce qui est lu et pas encore donné à la boucle
private let READER_END = 72;
private let READER_SIZE = 80;
private let PIECE = 262_144;

private method lockIf(at: int) { if (hasTasks()) { lockAt(at); } }
private method unlockIf(at: int) { if (hasTasks()) { unlockAt(at); } }

private method(bool) isBigFile(path: int) { return (sizeOfFile(path) ?? 0) > PIECE; }

// Commence à lire ce fichier. 0 s'il est illisible.
private method(int) openReader(path: int, type: int, width: int) {
    if (isBigFile(path)) { return startReader(path, type, width); }
    let list = if (width == 0) fileLines(path, type) else if (width == 1) filePacked(path, 0, 1 << 62, type, "") else fileBytes(path, 0, 1 << 62, type, "");
    if (list == 0) { return 0; }
    let reader = newReader(-1, width);
    poke(reader + READER_LIST, list);
    showReader(reader);
    return reader;
}

private method(int) newReader(file: int, width: int) {
    let reader = take(READER_SIZE);
    fillBytes(reader, 0, READER_SIZE);
    poke(reader + READER_FILE, file);
    poke(reader + READER_WIDTH, width);
    return reader;
}

// Les autres tâches la connaissent : elles peuvent avoir à la finir avant de changer un fichier.
private method showReader(reader: int) {
    lockIf(common() + READING);
    poke(reader + READER_NEXT, Shared.readers);
    Shared.readers = reader;
    unlockIf(common() + READING);
}

private method(int) startReader(path: int, type: int, width: int) {
    let file = openToRead(path);
    if (file < 0) { return 0; }
    let reader = newReader(file, width);
    poke(reader + READER_LEFT, max(regularSize(file), 0));
    widenReader(reader, PIECE);
    while (peek(reader + READER_END) < 3 && fillReader(reader)) { }
    if (width == 0) { poke(reader + READER_START, markSize(peek(reader + READER_BUFFER), peek(reader + READER_END))); }
    showReader(reader);
    poke(reader + READER_LIST, readPiece(reader, type));
    return reader;
}

// Le prochain morceau, ou 0 s'il n'y en a plus.
private method(int) nextPiece(reader: int) {
    if (peek(reader + READER_BUFFER) == 0) { return 0; }        // un petit fichier : tout était dans le premier
    let old = peek(reader + READER_LIST);
    let list = readPiece(reader, peek(old + 8));
    poke(reader + READER_LIST, list);
    release(old);
    return if (peek(list + 16) == 0) 0 else list;
}

// Un tableau du morceau suivant, qui finit avec une ligne ; vide à la fin du fichier.
private method(int) readPiece(reader: int, type: int) {
    lockIf(reader + READER_GATE);
    let width = peek(reader + READER_WIDTH);
    var end = endOfPiece(reader, width);
    while (end < 0) {
        let start = peek(reader + READER_START);
        let used = peek(reader + READER_END) - start;
        moveBytes(peek(reader + READER_BUFFER), peek(reader + READER_BUFFER) + start, used);
        poke(reader + READER_START, 0);
        poke(reader + READER_END, used);
        if (used == peek(reader + READER_ROOM)) { widenReader(reader, 2 * used); }          // une très longue ligne
        fillReader(reader);
        end = endOfPiece(reader, width);
    }
    let start = peek(reader + READER_START);
    let from = peek(reader + READER_BUFFER) + start;
    let list = if (width == 0) linesOf(from, from + end - start, type) else bytesAt(from, end - start, type, width);
    poke(reader + READER_START, end);
    unlockIf(reader + READER_GATE);
    return list;
}

// Où s'arrête le prochain morceau, parmi ce qui est déjà lu ; -1 s'il faut en lire plus.
private method(int) endOfPiece(reader: int, width: int) {
    let start = peek(reader + READER_START);
    let end = peek(reader + READER_END);
    let isLast = peek(reader + READER_FILE) < 0;
    let limit = min(end, start + PIECE);
    if (limit == end && isLast) { return end; }
    if (width != 0) { return if (limit > start) limit else -1; }
    let from = peek(reader + READER_BUFFER);
    var i = limit;
    while (i > start) {
        if (peek1(from + i - 1) == 10) { return i; }
        i--;
    }
    i = limit;
    while (i < end) {
        i++;
        if (peek1(from + i - 1) == 10) { return i; }
    }
    return if (isLast) end else -1;
}

// Lit ce qui tient encore. Faux à la fin du fichier, que cela referme.
private method(bool) fillReader(reader: int) {
    let end = peek(reader + READER_END);
    let wanted = min(peek(reader + READER_LEFT), peek(reader + READER_ROOM) - end);
    let got = if (wanted == 0) 0 else readPart(peek(reader + READER_FILE), peek(reader + READER_BUFFER) + end, wanted);
    if (got < 0) { panic("Je n'arrive plus à lire la suite de ce fichier.", null); }
    poke(reader + READER_END, end + got);
    poke(reader + READER_LEFT, peek(reader + READER_LEFT) - got);
    if (got == 0) {
        closeFile(peek(reader + READER_FILE));
        poke(reader + READER_FILE, -1);
    }
    return got > 0;
}

private method widenReader(reader: int, size: int) {
    let old = peek(reader + READER_ROOM);
    poke(reader + READER_BUFFER, if (old == 0) take(size) else widen(peek(reader + READER_BUFFER), old, peek(reader + READER_END), size));
    poke(reader + READER_ROOM, size);
}

// Un fichier va peut-être changer : lit tout ce qui reste de ceux en cours de lecture.
private method loadReaders() {
    if (!hasTasks() && Shared.readers == 0) { return; }
    lockIf(common() + READING);
    var reader = Shared.readers;
    while (reader != 0) {
        lockIf(reader + READER_GATE);
        if (peek(reader + READER_FILE) >= 0) {
            let whole = peek(reader + READER_END) + peek(reader + READER_LEFT);
            if (whole > peek(reader + READER_ROOM)) { widenReader(reader, whole); }
            while (fillReader(reader)) { }
        }
        unlockIf(reader + READER_GATE);
        reader = peek(reader + READER_NEXT);
    }
    unlockIf(common() + READING);
}

// La boucle est finie, peut-être avant la fin du fichier.
private method closeReader(reader: int) {
    if (reader == 0) { return; }
    lockIf(common() + READING);
    var at = Shared.readers;
    if (at == reader) { Shared.readers = peek(reader + READER_NEXT); }
    else {
        while (peek(at + READER_NEXT) != reader) { at = peek(at + READER_NEXT); }
        poke(at + READER_NEXT, peek(reader + READER_NEXT));
    }
    unlockIf(common() + READING);
    if (peek(reader + READER_FILE) >= 0) { closeFile(peek(reader + READER_FILE)); }
    if (peek(reader + READER_ROOM) > 0) { give(peek(reader + READER_BUFFER), peek(reader + READER_ROOM)); }
    release(peek(reader + READER_LIST));
    give(reader, READER_SIZE);
}

// Toutes les lignes d'un gros fichier, sans l'avoir jamais en entier à côté d'elles.
private method(int) bigLines(path: int, type: int) {
    let reader = startReader(path, type, 0);
    if (reader == 0) { return 0; }
    let all = peek(reader + READER_LIST);
    while (true) {
        let part = readPiece(reader, type);
        let count = peek(part + 16);
        if (peek(all + 16) + count > peek(all + 24)) { widenList(all, count, 8); }
        copyWords(peek(all + 32) + peek(all + 16) * 8, peek(part + 32), count * 8);
        poke(all + 16, peek(all + 16) + count);
        poke(part + 16, 0);                 // ses lignes sont maintenant dans l'autre
        release(part);
        if (count == 0) { break; }
    }
    poke(reader + READER_LIST, 0);
    closeReader(reader);
    return all;
}

private method(int) bytesAt(from: int, count: int, type: int, width: int) {
    let list = newList(type, count, width);
    let to = peek(list + 32);
    if (width == 1) { copyWords(to, from, count); } else { for (let i in 0..<count) { poke(to + i * 8, peek1(from + i)); } }
    return list;
}
