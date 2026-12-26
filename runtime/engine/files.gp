// --- Fichiers et système ------------------------------------------------------------------------------------
// Un échec donne null ou false : c'est au programme de décider quoi faire. Chaque texte est suivi d'un octet nul, comme le système l'attend.

private let IS_FOLDER = 0x4000;
private let KIND_MASK = 0xF000;

// L'adresse de ce texte pour le système ; 0, qu'il refuse, si le texte contient un caractère de code 0 : le système s'y arrêterait, et
// ouvrirait un autre fichier que celui demandé.
private method(int) pathOf(s: int) { return if (lengthOfC(s + 40) == peek(s + 16)) s + 40 else 0; }
private method(int) cText(text: string) { return addressOf(text) + 40; }

// Ajoute le contenu de ce fichier au texte en construction, et ferme le fichier.
private method(bool) addFile(file: int) {
    var part = 4096;
    if (system(5, file, room() + STATE, 0) == 0) { part = max(peek(room() + STATE + 48) + 1, 4096); }     // une indication seulement
    while (true) {
        let to = openText(part);
        let count = system(0, file, to, Engine.textRoom - Engine.textTop);
        if (count == -4) { continue; }
        if (count <= 0) { system(3, file, 0, 0); return count == 0; }
        Engine.textTop += count;
        part = 4096;
    }
}

// Lit ce fichier à la fin du texte en construction, sans la marque invisible que certains logiciels Windows placent au début. Renvoie où il
// commence, ou -1.
private method(int) openFile(path: int) {
    let file = system(2, pathOf(path), 0x80000, 0);
    if (file < 0) { return -1; }
    let start = Engine.textTop;
    if (!addFile(file)) { Engine.textTop = start; return -1; }
    let at = Engine.text + start;
    let hasMark = Engine.textTop - start >= 3 && peek1(at) == 0xEF && peek1(at + 1) == 0xBB && peek1(at + 2) == 0xBF;
    return if (hasMark) start + 3 else start;
}

private method(int) fileText(path: int) {
    let start = Engine.textTop;
    let from = openFile(path);
    if (from < 0) { return 0; }
    let s = textFromBytes(Engine.text + from, Engine.textTop - from);
    Engine.textTop = start;
    return s;
}

private method(int) fileLines(path: int, type: int) {
    let start = Engine.textTop;
    var at = openFile(path);
    if (at < 0) { return 0; }
    let list = newList(type, 0, 8);
    while (at < Engine.textTop) {           // la dernière ligne n'a pas toujours de fin de ligne
        var end = at;
        while (end < Engine.textTop && peek1(Engine.text + end) != 10) { end++; }
        let size = end - at;
        let hasReturn = size > 0 && peek1(Engine.text + end - 1) == 13;
        pushWord(list, textFromBytes(Engine.text + at, if (hasReturn) size - 1 else size));
        at = end + 1;
    }
    Engine.textTop = start;
    return list;
}

private method(bool) saveBytesAt(path: int, from: int, count: int, isAppend: bool) {
    let file = system(2, pathOf(path), if (isAppend) 0x80441 else 0x80241, 438);
    if (file < 0) { return false; }
    let isWritten = writeBytesTo(file, from, count);
    return system(3, file, 0, 0) == 0 && isWritten;         // un disque plein ne se voit parfois qu'à la fermeture
}

private method(bool) saveText(path: int, text: int, isAppend: bool) { return saveBytesAt(path, text + 40, peek(text + 16), isAppend); }

private method(bool) saveBytes(path: int, list: int, isAppend: bool, where: string) {
    let count = peek(list + 16);
    checkBytes(list, 0, count, where);      // avant de toucher au fichier
    let to = openText(count);
    for (let i in 0..<count) { poke1(to + i, peek(peek(list + 32) + i * 8)); }
    return saveBytesAt(path, to, count, isAppend);
}

// `count` octets de ce fichier au plus, à partir de la place `from`.
private method(int) fileBytes(path: int, from: int, count: int, type: int, where: string) {
    if (from < 0) { panic("« readBytes » ne peut pas commencer avant le début du fichier", where); }
    if (count < 0) { panic("« readBytes » ne peut pas lire un nombre négatif d'octets", where); }
    let file = system(2, pathOf(path), 0x80000, 0);
    if (file < 0) { return 0; }
    let isKnown = system(5, file, room() + STATE, 0) == 0;
    if (isKnown && isFolderState(peek4(room() + STATE + 24))) { system(3, file, 0, 0); return 0; }     // un dossier s'ouvre, mais ne se lit pas
    let size = if (isKnown) peek(room() + STATE + 48) else 0;
    let part = openText(16384);
    var skipped = if (from > 0 && system(8, file, from, 0) < 0) from else 0;     // un tube ne sait pas sauter : on lit sans rien garder
    var got = 1;
    while (skipped > 0 && got != 0) {
        got = system(0, file, part, min(skipped, 16384));
        if (got > 0) { skipped -= got; } else if (got != -4) { break; }
    }
    let list = newRoomyList(type, min(max(size - from, 0), count), 8);
    var left = count;
    while (got != 0 && left > 0) {
        got = system(0, file, part, min(left, 16384));
        if (got == -4) { continue; }
        if (got < 0) { break; }
        let length = peek(list + 16);
        if (length + got > peek(list + 24)) { widenList(list, got, 8); }
        let to = peek(list + 32) + length * 8;
        for (let i in 0..<got) { poke(to + i * 8, peek1(part + i)); }
        poke(list + 16, length + got);
        left -= got;
    }
    system(3, file, 0, 0);
    if (got >= 0) { return list; }
    release(list);
    return 0;
}

// Ce que le système sait de ce fichier, rangé dans STATE. Renvoie sa sorte et ses droits, ou -1.
private method(int) stateOf(path: int) { return if (system(4, path, room() + STATE, 0) == 0) peek4(room() + STATE + 24) else -1; }
private method(int) linkStateOf(path: int) { return if (system(6, path, room() + STATE, 0) == 0) peek4(room() + STATE + 24) else -1; }
private method(bool) isFolderState(state: int) { return state >= 0 && (state & KIND_MASK) == IS_FOLDER; }

private method(bool) isFolder(path: int) { return isFolderState(stateOf(pathOf(path))); }
private method(bool) isFile(path: int) {
    let state = stateOf(pathOf(path));
    return state >= 0 && !isFolderState(state);
}
private method(int?) sizeOfFile(path: int) { return if (isFile(path)) peek(room() + STATE + 48) else null; }
private method(bool) removeFile(path: int) { return system(87, pathOf(path), 0, 0) == 0; }
private method(bool) removeFolder(path: int) { return system(84, pathOf(path), 0, 0) == 0; }

// Permet de lancer ce fichier à tous ceux qui peuvent le lire.
private method(bool) allowRunning(path: int) {
    let state = stateOf(pathOf(path));
    return state >= 0 && (state & KIND_MASK) == 0x8000 && system(90, pathOf(path), state & 4095 | (state & 292) >> 2, 0) == 0;
}

// Crée ce dossier et ceux qui manquent au-dessus ; vrai aussi s'il existe déjà.
private method(bool) makeFolder(path: int) {
    let name = textOf(path + 40, peek(path + 16));
    let at = pathOf(name);
    if (at != 0) {
        for (let i in 1..<peek(path + 16)) {
            if (peek1(at + i) != 47) { continue; }
            poke1(at + i, 0);
            system(83, at, 511, 0);         // un échec se verra au dossier suivant
            poke1(at + i, 47);
        }
    }
    let isDone = at != 0 && (system(83, at, 511, 0) == 0 || isFolderState(stateOf(at)));
    release(name);
    return isDone;
}

// Les noms de ce que contient un dossier, dans l'ordre de sort().
private method(int) folderNames(path: int, type: int) {
    let file = system(2, pathOf(path), 0x90000, 0);
    if (file < 0) { return 0; }
    let list = newList(type, 0, 8);
    let part = take(32768);
    var count = system(217, file, part, 32768);
    while (count > 0) {
        var at = part;
        while (at < part + count) {
            let name = at + 19;
            let isSelf = peek1(name) == 46 && (peek1(name + 1) == 0 || peek1(name + 1) == 46 && peek1(name + 2) == 0);
            if (!isSelf) { pushWord(list, textFromBytes(name, lengthOfC(name))); }
            at += peek2(at + 16);
        }
        count = system(217, file, part, 32768);
    }
    system(3, file, 0, 0);
    give(part, 32768);
    if (count < 0) { release(list); return 0; }
    sortTexts(list, 8);
    return list;
}

// Copie octet par octet, avec les mêmes droits et la même date : c'est parfois tout ce qui dit de quand est un fichier. Jamais par-dessus un
// autre fichier, même créé entre-temps.
private method(bool) copyPath(from: int, to: int) {
    let state = stateOf(from);
    if (state < 0 || isFolderState(state)) { return false; }
    let times = room() + SCRATCH;
    copyBytes(times, room() + STATE + 72, 32);
    let input = system(2, from, 0x80000, 0);
    if (input < 0) { return false; }
    let output = system(2, to, 0x800C1, state & 511);
    if (output < 0) { system(3, input, 0, 0); return false; }
    let part = take(65536);
    var isCopied = true;
    while (isCopied) {
        let count = system(0, input, part, 65536);
        if (count == -4) { continue; }
        if (count == 0) { break; }
        isCopied = count > 0 && writeBytesTo(output, part, count);
    }
    give(part, 65536);
    if (isCopied) { systemLong(280, output, 0, times, 0, 0, 0); }
    system(3, input, 0, 0);
    isCopied = system(3, output, 0, 0) == 0 && isCopied;
    if (!isCopied) { system(87, to, 0, 0); }                // il est à nous, et incomplet
    return isCopied;
}
private method(bool) copy(from: int, to: int) { return pathOf(from) != 0 && pathOf(to) != 0 && copyPath(pathOf(from), pathOf(to)); }

// Déplace un fichier, jamais un dossier. Un lien échoue si la destination existe, alors que renommer l'écraserait.
private method(bool) move(source: int, target: int) {
    let from = pathOf(source);
    let to = pathOf(target);
    let state = linkStateOf(from);
    if (to == 0 || state < 0 || isFolderState(state)) { return false; }
    let error = systemLong(265, -100, from, -100, to, 0, 0);
    var isAdded = error == 0;
    if (error == -18) { isAdded = copyPath(from, to); }     // vers un autre disque
    else if (!isAdded && error != -17 && linkStateOf(to) < 0) { return system(82, from, to, 0) == 0; }     // une clé USB ne connaît pas les liens
    if (isAdded && system(87, from, 0, 0) != 0) {
        system(87, to, 0, 0);
        return false;
    }
    return isAdded;
}

// Met un fichier à la place d'un autre, d'un seul coup : à aucun moment il ne manque, même si l'ordinateur s'éteint.
private method(bool) replace(source: int, target: int) {
    let from = pathOf(source);
    let state = linkStateOf(from);
    if (state < 0 || isFolderState(state)) { return false; }
    let file = system(2, from, 0x80000, 0);
    if (file >= 0) {                        // ce qu'il contient doit être sur le disque avant qu'il ne prenne la place de l'autre
        system(74, file, 0, 0);
        system(3, file, 0, 0);
    }
    return system(82, from, pathOf(target), 0) == 0;
}

// Le chemin depuis la racine, sans « .. » ni lien : deux chemins d'un même fichier n'en font plus qu'un.
private method(int) wholePath(path: int) {
    let file = system(2, pathOf(path), 0x280000, 0);        // sans l'ouvrir vraiment
    if (file < 0) { return 0; }
    let start = Engine.textTop;
    addWords("/proc/self/fd/${file}\0");
    let to = openText(4096);                // peut déplacer le texte en construction : son adresse se demande après
    let count = system(89, Engine.text + start, to, 4096);
    let text = if (count > 0) textFromBytes(Engine.text + Engine.textTop, count) else 0;
    Engine.textTop = start;
    system(3, file, 0, 0);
    return text;
}

// L'adresse de ce que vaut cette variable du système, ou 0.
private method(int) findEnvironment(name: string) {
    let s = addressOf(name);
    let size = peek(s + 16);
    var at = Shared.stack + peek(Shared.stack) * 8 + 16;
    while (peek(at) != 0) {
        if (sameStart(peek(at), s + 40, size) && peek1(peek(at) + size) == 61) { return peek(at) + size + 1; }
        at += 8;
    }
    return 0;
}
private method(bool) sameStart(a: int, b: int, count: int) {        // s'arrête à la fin de a
    for (let i in 0..<count) { if (peek1(a + i) != peek1(b + i)) { return false; } }
    return true;
}

private method(int) environmentText(name: int) {
    let value = if (pathOf(name) == 0) 0 else findEnvironment(sharedText(name));
    return if (value == 0) 0 else textFromBytes(value, lengthOfC(value));
}

// Un dossier neuf, vide, que seul l'utilisateur du programme peut lire.
private method(int) makeTempFolder() {
    let root = findEnvironment("TMPDIR");
    let start = Engine.textTop;
    if (root == 0 || peek1(root) == 0) { addWords("/tmp"); } else { addBytes(root, lengthOfC(root)); }
    addWords("/gallop-");
    let name = Engine.textTop;
    addWords("XXXXXX\0");
    var error = -17;
    while (error == -17) {                  // ce nom est déjà pris
        system(318, room() + SCRATCH, 8, 0);
        var left = peek(room() + SCRATCH) & 0x7FFFFFFFFFFF;
        for (let i in 0..5) {
            let n = left % 62;
            poke1(Engine.text + name + i, if (n < 10) 48 + n else if (n < 36) 55 + n else 61 + n);
            left /= 62;
        }
        error = system(83, Engine.text + start, 448, 0);
    }
    let size = Engine.textTop - start - 1;
    let text = if (error == 0) textFromBytes(Engine.text + start, size) else 0;
    if (text != 0 && peek(text + 16) != size) {             // un chemin qui n'est pas de l'UTF-8 : le programme ne retrouverait pas le dossier
        system(84, Engine.text + start, 0, 0);
        Engine.textTop = start;
        release(text);
        return 0;
    }
    Engine.textTop = start;
    return text;
}

// Lance un programme et attend sa fin. Renvoie son code, ou 128 + le numéro du signal qui l'a arrêté, comme le font les terminaux ; rien s'il
// n'a pas pu être lancé.
private method(int?) launch(program: int, args: int) {
    flushOutput();                          // ce qui a déjà été affiché passe avant ce qu'affichera l'autre programme
    let count = peek(args + 16) + 2;
    let list = take(count * 8);
    var isValid = pathOf(program) != 0;
    poke(list, program + 40);
    for (let i in 1..<count - 1) {
        let arg = peek(peek(args + 32) + i * 8 - 8);
        if (pathOf(arg) == 0) { isValid = false; }
        poke(list + i * 8, arg + 40);
    }
    poke(list + count * 8 - 8, 0);
    let pipe = room() + SCRATCH;
    if (!isValid || system(293, pipe, 0x80000, 0) != 0) { give(list, count * 8); return null; }
    let reading = peek4(pipe);
    let writing = peek4(pipe + 4);
    // Ctrl-C s'adresse à l'autre programme : celui-ci continue, pour pouvoir finir son travail. SIGCHLD ignoré ferait perdre le code de fin.
    // Plusieurs tâches peuvent en lancer un : la dernière remet tout en place.
    let old = common() + SIGNALS + 16;
    let none = room() + STATE;
    if (hasTasks()) { lock(SIGNALS); }
    if (Shared.running == 0) {
        for (let i, signal in [2, 3, 17]) {
            fillBytes(none, 0, 32);
            poke(none, if (signal == 17) 0 else 1);
            systemLong(13, signal, none, old + i * 32, 8, 0, 0);
        }
    }
    Shared.running++;
    if (hasTasks()) { unlock(SIGNALS); lock(MEMORY); }      // personne ne doit être en train de prendre de la mémoire : la copie l'attendrait
    let child = system(57, 0, 0, 0);
    if (hasTasks()) { unlock(MEMORY); }
    if (child == 0) {
        for (let i in 0..1) {
            fillBytes(none, 0, 32);
            if (peek(old + i * 32) != 1) { systemLong(13, i + 2, none, 0, 8, 0, 0); }
        }
        runInstead(program, list);
        writeBytesTo(writing, list, 1);     // seulement s'il n'a pas pu être lancé
        system(231, 127, 0, 0);         // sans rien terminer de ce qui appartient au programme
    }
    system(3, writing, 0, 0);
    var isStarted = child > 0;
    if (isStarted) {
        var got = system(0, reading, pipe, 1);
        while (got == -4) { got = system(0, reading, pipe, 1); }
        if (got > 0) { isStarted = false; }
        while (systemLong(61, child, pipe, 0, 0, 0, 0) == -4) {}
    }
    let status = peek4(pipe);
    system(3, reading, 0, 0);
    if (hasTasks()) { lock(SIGNALS); }
    Shared.running--;
    if (Shared.running == 0) { for (let i, signal in [2, 3, 17]) { systemLong(13, signal, old + i * 32, 0, 8, 0, 0); } }
    if (hasTasks()) { unlock(SIGNALS); }
    give(list, count * 8);
    if (!isStarted) { return null; }
    return if ((status & 127) != 0) 128 + (status & 127) else status >> 8 & 255;
}

// Remplace ce programme par celui-là, cherché dans les dossiers de PATH si son nom n'en donne pas. Ne revient qu'en cas d'échec.
private method runInstead(program: int, list: int) {
    let environment = Shared.stack + peek(Shared.stack) * 8 + 16;
    if (containsText(program, addressOf("/"))) { system(59, program + 40, list, environment); return; }
    if (peek(program + 16) == 0) { return; }
    let path = findEnvironment("PATH");
    var at = if (path == 0) cText("/bin:/usr/bin") else path;
    while (true) {
        let from = at;
        while (peek1(at) != 0 && peek1(at) != 58) { at++; }
        let start = Engine.textTop;
        addBytes(from, at - from);
        if (at > from) { addChar(47); }
        addText(program);
        addChar(0);
        system(59, Engine.text + start, list, environment);
        Engine.textTop = start;
        if (peek1(at) == 0) { return; }
        at++;
    }
}
