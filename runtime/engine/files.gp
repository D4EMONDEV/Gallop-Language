// --- Fichiers et système ------------------------------------------------------------------------------------
// Un échec donne null ou false : c'est au programme de décider quoi faire. Chaque texte est suivi d'un octet nul, comme le système l'attend.

// L'adresse de ce texte pour le système ; 0, qu'il refuse, si le texte contient un caractère de code 0 : le système s'y arrêterait, et
// ouvrirait un autre fichier que celui demandé.
private method(int) pathOf(s: int) { return if (lengthOfC(s + TEXT) == textSize(s)) s + TEXT else 0; }
private method(int) cText(text: string) { return addressOf(text) + TEXT; }

// Une adresse que l'on peut confier au navigateur ou à la messagerie. Tout le reste est le nom d'un fichier ou d'un dossier.
private method(bool) isWebAddress(s: int) {
    let start = sharedText(s).toLower();
    return start.startsWith("https://") || start.startsWith("http://") || start.startsWith("mailto:");
}

// L'écrit dans le texte en construction. Un espace ou un guillemet y couperait la commande du navigateur ; un signe invisible n'y a pas sa place.
private method(bool) addAddress(s: int) {
    for (let i in 0..<textSize(s)) {
        let c = peek1(s + TEXT + i);
        if (c < 32 || c == 127) { return false; }
        if (c == 32) { addWords("%20"); } else if (c == 34) { addWords("%22"); } else { addBytes(s + TEXT + i, 1); }
    }
    return true;
}

// Ajoute le contenu de ce fichier au texte en construction, et ferme le fichier.
private method(bool) addFile(file: int) {
    var part = max(sizeOfOpen(file) + 1, 4096);     // une indication seulement
    while (true) {
        let to = openText(part);
        let count = readPart(file, to, Engine.textRoom - Engine.textTop);
        if (count <= 0) { closeFile(file); return count == 0; }
        Engine.textTop += count;
        part = 4096;
    }
}

// Lit ce fichier à la fin du texte en construction, sans la marque invisible que certains logiciels Windows placent au début. Renvoie où il
// commence, ou -1.
private method(int) openFile(path: int) {
    let file = openToRead(path);
    if (file < 0) { return -1; }
    let start = Engine.textTop;
    if (!addFile(file)) { Engine.textTop = start; return -1; }
    return start + markSize(Engine.text + start, Engine.textTop - start);
}

// Combien d'octets prend cette marque, si le fichier commence par elle.
private method(int) markSize(at: int, size: int) {
    return if (size >= 3 && peek1(at) == 0xEF && peek1(at + 1) == 0xBB && peek1(at + 2) == 0xBF) 3 else 0;
}

private method(int) fileText(path: int) {
    if (isBigFile(path)) {
        let s = bigText(path);
        if (s != 0) { return s; }
    }
    let start = Engine.textTop;
    let from = openFile(path);
    if (from < 0) { return 0; }
    let s = textFromBytes(Engine.text + from, Engine.textTop - from);
    Engine.textTop = start;
    return s;
}

// Un gros fichier est lu là où il restera. 0 s'il faut s'y prendre autrement : ce n'est pas un texte valide, par exemple, ou il vient de changer.
private method(int) bigText(path: int) {
    let file = openToRead(path);
    if (file < 0) { return 0; }
    let size = max(regularSize(file), 0);
    let s = newText(size);
    var filled = 0;
    var got = 1;
    while (filled < size && got > 0) {
        got = readPart(file, s + TEXT + filled, size - filled);
        filled += max(got, 0);
    }
    let isWhole = filled == size && readPart(file, room() + SCRATCH, 1) == 0;
    closeFile(file);
    let chars = if (isWhole && markSize(s + TEXT, size) == 0) charsIn(s + TEXT, size) else -1;
    if (chars < 0) { release(s); return 0; }
    poke4(s + 20, chars);
    return s;
}

private method(int) fileLines(path: int, type: int) {
    if (isBigFile(path)) { return bigLines(path, type); }
    let start = Engine.textTop;
    let at = openFile(path);
    if (at < 0) { return 0; }
    let list = linesOf(Engine.text + at, Engine.text + Engine.textTop, type);
    Engine.textTop = start;
    return list;
}

private method(int) endOfLine(from: int, last: int) {
    var at = from;
    let tens = pairOf(10 * ONES);
    while (at + 16 <= last) {
        let found = foundBits(pairSame(pairAt(at), tens));
        if (found != 0) { return foundAt(at, found); }
        at += 16;
    }
    while (at < last && peek1(at) != 10) { at++; }
    return at;
}

private method(int) linesOf(from: int, last: int, type: int) {
    let list = newList(type, 0, 8);
    var at = from;
    while (at < last) {                     // la dernière ligne n'a pas toujours de fin de ligne
        let end = endOfLine(at, last);
        let size = end - at;
        let hasReturn = size > 0 && peek1(end - 1) == 13;
        pushWord(list, textFromBytes(at, if (hasReturn) size - 1 else size));
        at = end + 1;
    }
    return list;
}

private method(bool) saveBytesAt(path: int, from: int, count: int, isAppend: bool) {
    let file = openToWrite(path, isAppend);
    if (file < 0) { return false; }
    let isWritten = writeBytesTo(file, from, count);
    return closeFile(file) && isWritten;         // un disque plein ne se voit parfois qu'à la fermeture
}

private method(bool) saveText(path: int, text: int, isAppend: bool) { return saveBytesAt(path, text + TEXT, textSize(text), isAppend); }

private method(bool) saveBytes(path: int, list: int, isAppend: bool, where: string) {
    let count = peek(list + 16);
    checkBytes(list, 0, count, where);      // avant de toucher au fichier
    let to = openText(count);
    for (let i in 0..<count) { poke1(to + i, peek(peek(list + 32) + i * 8)); }
    return saveBytesAt(path, to, count, isAppend);
}

private method checkPart(from: int, count: int, where: string) {
    if (from < 0) { panic("« readBytes » ne peut pas commencer à la place ${from}, avant le début du fichier.", where); }
    if (count < 0) { panic("« readBytes » ne peut pas lire ${count} octets.", where); }
}

// Ouvre ce fichier, et y va jusqu'à la place `from`. Négatif s'il est illisible.
private method(int) openPart(path: int, from: int, count: int, where: string) {
    checkPart(from, count, where);
    let file = openToRead(path);
    if (file < 0) { return -1; }
    if (sizeOfOpen(file) == -2) { closeFile(file); return -1; }
    let part = openText(16384);
    var skipped = if (from > 0 && !skipTo(file, from)) from else 0;     // un tube ne sait pas sauter : on lit sans rien garder
    var got = 1;
    while (skipped > 0 && got != 0) {
        got = readPart(file, part, min(skipped, 16384));
        if (got < 0) { closeFile(file); return -1; }
        skipped -= got;
    }
    return file;
}

// `count` octets de ce fichier au plus, à partir de la place `from`.
private method(int) fileBytes(path: int, from: int, count: int, type: int, where: string) {
    let file = openPart(path, from, count, where);
    if (file < 0) { return 0; }
    let list = newRoomyList(type, min(max(sizeOfOpen(file) - from, 0), count), 8);
    let part = openText(16384);
    var got = 1;
    var left = count;
    while (got != 0 && left > 0) {
        got = readPart(file, part, min(left, 16384));
        if (got < 0) { break; }
        let length = peek(list + 16);
        if (length + got > peek(list + 24)) { widenList(list, got, 8); }
        let to = peek(list + 32) + length * 8;
        for (let i in 0..<got) { poke(to + i * 8, peek1(part + i)); }
        poke(list + 16, length + got);
        left -= got;
    }
    closeFile(file);
    if (got >= 0) { return list; }
    release(list);
    return 0;
}

// --- Fichiers que le programme emporte : voir compiler/carried.gp ---
// `file` désigne trois nombres : le nom de ce fichier, où est son contenu dans l'exécutable, et sa taille.

private method(int) insideText(file: int) {
    let at = peek(file + 8);
    let size = peek(file + 16);
    let mark = markSize(at, size);
    return textFromBytes(at + mark, size - mark);
}

private method(int) insideLines(file: int, type: int) {
    let at = peek(file + 8);
    let size = peek(file + 16);
    return linesOf(at + markSize(at, size), at + size, type);
}

private method(int) insideBytes(file: int, from: int, count: int, type: int, where: string) {
    checkPart(from, count, where);
    let size = min(max(peek(file + 16) - from, 0), count);
    let list = newRoomyList(type, size, 8);
    let to = peek(list + 32);
    let start = peek(file + 8) + from;
    for (let i in 0..<size) { poke(to + i * 8, peek1(start + i)); }
    poke(list + 16, size);
    return list;
}

// Le chemin de ce fichier, pour tout ce qui ne sait pas lire dans l'exécutable : il en sort la première fois, dans un dossier provisoire.
private method(int) insidePath(file: int, where: string) {
    if (hasTasks()) { lock(CARRIED); }
    let start = Engine.textTop;
    var path = 0;
    if (Shared.carried != 0 || prepareCarried()) {
        addBytes(Shared.carried, lengthOfC(Shared.carried));
        addChar(47);
        addText(peek(file));
        path = textFromBytes(Engine.text + start, Engine.textTop - start);
        // Le programme a pu l'effacer, ou le raccourcir.
        if (sizeOfFile(path) != peek(file + 16) && !putOutside(file, path)) { release(path); path = 0; }
    }
    Engine.textTop = start;
    if (hasTasks()) { unlock(CARRIED); }
    if (path == 0) { panic("Je n'arrive pas à sortir « ${sharedText(peek(file))} » du programme.\nPourquoi : le disque est peut-être plein, ou il manque un dossier provisoire.", where); }
    return path;
}
private method(bool) prepareCarried() {
    let folder = makeTempFolder();
    if (folder == 0) { return false; }
    let size = textSize(folder) + 1;
    Shared.carried = take(size);            // un objet n'appartient pas à toutes les tâches
    copyBytes(Shared.carried, pathOf(folder), size);
    release(folder);
    return true;
}
private method(bool) putOutside(file: int, path: int) {
    let start = Engine.textTop;
    var last = textSize(path) - 1;
    while (peek1(path + TEXT + last) != 47) { last--; }
    addBytes(path + TEXT, last);
    addWords("\0");
    makePath(nameAt(start), 448);            // un échec se verra au fichier
    Engine.textTop = start;
    if (saveBytesAt(path, peek(file + 8), peek(file + 16), false)) { return true; }
    removeFile(path);
    return false;
}

// Crée ce dossier et ceux qui manquent au-dessus ; vrai aussi s'il existe déjà.
private method(bool) makeFolder(path: int) {
    let name = textOf(path + TEXT, textSize(path));
    let isDone = makePath(pathOf(name), 511);
    release(name);
    return isDone;
}

// Le chemin depuis la racine, sans « .. » ni lien : deux chemins d'un même fichier n'en font plus qu'un.
private method(int) wholePath(path: int) {
    let start = Engine.textTop;
    let text = if (addRealPath(pathOf(path))) textFromBytes(Engine.text + start, Engine.textTop - start) else 0;
    Engine.textTop = start;
    return text;
}

private method(bool) sameStart(a: int, b: int, count: int) {        // s'arrête à la fin de a
    for (let i in 0..<count) { if (peek1(a + i) != peek1(b + i)) { return false; } }
    return true;
}

private method(int) environmentText(name: int) {
    let value = if (pathOf(name) == 0) 0 else findEnvironment(sharedText(name));
    return if (value == 0) 0 else textFromBytes(value, lengthOfC(value));
}

// Un dossier neuf, vide, que seul l'utilisateur du programme peut lire. Il s'effacera à la fin.
private method(int) makeTempFolder() {
    let start = Engine.textTop;
    addTempRoot();
    addWords("/gallop-");
    let name = Engine.textTop;
    addWords("XXXXXX\0");
    var error = EXISTS;
    while (error == EXISTS) {               // ce nom est déjà pris
        fillRandom(room() + SCRATCH);
        var left = peek(room() + SCRATCH) & 0x7FFFFFFFFFFF;
        for (let i in 0..5) {
            let n = left % 62;
            poke1(Engine.text + name + i, if (n < 10) 48 + n else if (n < 36) 55 + n else 61 + n);
            left /= 62;
        }
        error = makeOwnFolder(Engine.text + start);
    }
    let size = Engine.textTop - start - 1;
    let text = if (error == 0) textFromBytes(Engine.text + start, size) else 0;
    if (text != 0 && textSize(text) != size) {             // un chemin qui n'est pas de l'UTF-8 : le programme ne retrouverait pas le dossier
        removeEmpty(Engine.text + start);
        Engine.textTop = start;
        release(text);
        return 0;
    }
    if (text != 0) { keepTemp(start); }
    Engine.textTop = start;
    return text;
}
