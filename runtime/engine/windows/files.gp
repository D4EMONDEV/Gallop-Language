// --- Fichiers et programmes, sous Windows ----------------------------------------------------------------------

private let IS_READ_ONLY = 1;
private let IS_FOLDER = 16;
private let IS_LINK = 1024;                 // ou une autre sorte de renvoi : ce qu'il désigne est ailleurs
private let NO_FILE = -1;

// Ses réglages, ou NO_FILE. Le reste de ce que Windows en sait est dans STATE : la date à 20, la taille à 28.
private method(int) stateOf(path: int) {
    if (path == 0) { return NO_FILE; }
    let name = widePath(path);
    let isKnown = askShort("GetFileAttributesExW", [name, 0, room() + STATE]) != 0;
    dropWide(name);
    return if (isKnown) peek4(room() + STATE) else NO_FILE;
}
private method(bool) isFolderState(state: int) { return state != NO_FILE && (state & IS_FOLDER) != 0; }

private method(bool) isFolder(path: int) { return isFolderState(stateOf(pathOf(path))); }
private method(bool) isFile(path: int) {
    let state = stateOf(pathOf(path));
    return state != NO_FILE && !isFolderState(state);
}
private method(int?) sizeOfFile(path: int) {
    return if (isFile(path)) peek4(room() + STATE + 28) << 32 | peek4(room() + STATE + 32) else null;
}

// Un fichier protégé contre l'écriture s'efface aussi, comme sous Linux.
private method(bool) removeFile(path: int) { return pathOf(path) != 0 && removeNamed(pathOf(path)); }
private method(bool) removeNamed(path: int) {
    let state = stateOf(path);
    if (state == NO_FILE || isFolderState(state)) { return false; }
    let name = widePath(path);
    if ((state & IS_READ_ONLY) != 0) { askShort("SetFileAttributesW", [name, state & ~IS_READ_ONLY]); }
    let isDone = askShort("DeleteFileW", [name]) != 0;
    dropWide(name);
    return isDone;
}
private method(bool) removeFolder(path: int) { return pathOf(path) != 0 && removeEmpty(pathOf(path)); }
private method(bool) removeEmpty(path: int) {
    let name = widePath(path);
    let isDone = askShort("RemoveDirectoryW", [name]) != 0;
    dropWide(name);
    return isDone;
}

// Windows lance un fichier d'après son nom : il n'y a rien à permettre.
private method(bool) allowRunning(path: int) { return isFile(path); }

// Peut-on le lancer ?
private method(bool) canRun(path: int) {
    if (!isFile(path)) { return false; }
    let end = path + 40 + peek(path + 16);
    return peek(path + 16) > 4 && [".exe", ".com", ".bat", ".cmd"].any(kind => sameLetters(end - 4, addressOf(kind) + 40, 4));
}
// Sans tenir compte des majuscules.
private method(bool) sameLetters(a: int, b: int, size: int) {
    for (let i in 0..<size) {
        let c = peek1(a + i);
        if ((if (c >= 65 && c <= 90) c + 32 else c) != peek1(b + i)) { return false; }
    }
    return true;
}

// Un lien, et non une autre sorte de renvoi, comme un fichier que Windows garde ailleurs.
private method(bool) isLinkAt(path: int) {
    let state = stateOf(pathOf(path));
    if (state == NO_FILE || (state & IS_LINK) == 0) { return false; }
    let found = openSearch(pathOf(path));
    if (found == -1) { return false; }
    let isNamed = (peek4(found + 8 + 36) & 0x20000000) != 0;
    closeFolder(found);
    return isNamed;
}

private method(bool) makePath(at: int, rights: int) {
    if (at == 0 || peek1(at) == 0) { return false; }
    var i = 1;
    while (peek1(at + i) != 0) {
        let c = peek1(at + i);
        if (c == 47 || c == 92) {
            poke1(at + i, 0);
            createFolderAt(at);             // un échec se verra au dossier suivant
            poke1(at + i, c);
        }
        i++;
    }
    return createFolderAt(at) || isFolderState(stateOf(at));
}
private method(bool) createFolderAt(path: int) {
    let name = widePath(path);
    let isDone = askShort("CreateDirectoryW", [name, 0]) != 0;
    dropWide(name);
    return isDone;
}

// Avec la même date et les mêmes réglages. Jamais par-dessus un autre fichier, même créé entre-temps.
private method(bool) copy(from: int, to: int) { return pathOf(from) != 0 && pathOf(to) != 0 && copyPath(pathOf(from), pathOf(to)); }
private method(bool) copyPath(from: int, to: int) {
    let source = widePath(from);
    let target = widePath(to);
    let isDone = askShort("CopyFileW", [source, target, 1]) != 0;
    dropWide(source);
    dropWide(target);
    return isDone;
}

// 2 : au besoin sur un autre disque ; 8 : ne répond qu'une fois tout écrit ; 1 : à la place de ce qui s'y trouve.
private method(bool) moveNamed(from: int, to: int, how: int) {
    let source = widePath(from);
    let target = widePath(to);
    let isDone = askShort("MoveFileExW", [source, target, how]) != 0;
    dropWide(source);
    dropWide(target);
    return isDone;
}

// Déplace un fichier, jamais un dossier, et sans rien remplacer.
private method(bool) move(source: int, target: int) { return isFile(source) && pathOf(target) != 0 && moveNamed(pathOf(source), pathOf(target), 10); }

// Met un fichier à la place d'un autre, d'un seul coup : à aucun moment il ne manque, même si l'ordinateur s'éteint.
private method(bool) replace(source: int, target: int) {
    if (!isFile(source) || pathOf(target) == 0) { return false; }
    let file = openNamed(pathOf(source), 0x40000000, 3, 0x80);
    if (file >= 0) {                        // ce qu'il contient doit être sur le disque avant qu'il ne prenne la place de l'autre
        askShort("FlushFileBuffers", [file]);
        closeFile(file);
    }
    return moveNamed(pathOf(source), pathOf(target), 9);
}

// Ajoute au texte en construction le chemin complet de ce fichier, sans « .. » ni lien. Faux s'il n'existe pas.
private method(bool) addRealPath(path: int) {
    let file = openNamed(path, 0, 3, ANY_KIND);
    if (file < 0) { return false; }
    let isFound = addPathOf(file);
    closeFile(file);
    return isFound;
}
private method(bool) addPathOf(file: int) {
    let part = take(65536);
    let size = askShort("GetFinalPathNameByHandleW", [file, part, 32767, 0]);
    let isFound = size > 0 && size < 32767;
    if (isFound) {
        // \\?\C:\jeux, ou \\?\UNC\serveur\jeux
        let isFar = size > 8 && peek2(part + 8) == 85 && peek2(part + 10) == 78 && peek2(part + 12) == 67 && peek2(part + 14) == 92;
        if (isFar) { addWords("//"); addWidePath(part + 16, size - 8); } else { addWidePath(part + 8, size - 4); }
    }
    give(part, 65536);
    return isFound;
}

// --- Lancer un programme ---

// Lance un programme et attend sa fin. Renvoie son code, ou 128 + un numéro s'il s'est arrêté brusquement, comme sous Linux ; rien s'il n'a pas
// pu être lancé. Windows le cherche à côté de ce programme, puis dans les dossiers de PATH, et ajoute « .exe » au besoin.
private method(int?) launch(program: int, args: int) {
    flushOutput();                          // ce qui a déjà été affiché passe avant ce qu'affichera l'autre programme
    let start = Engine.textTop;
    let isReady = pathOf(program) != 0 && peek(program + 16) > 0 && addCommand(program, args);
    addChar(0);
    let line = if (isReady) wideOf(Engine.text + start) else 0;
    Engine.textTop = start;
    if (line == 0) { return null; }
    let code = startProgram(0, line);
    dropWide(line);
    return if (code < 0) null else code;
}

// `path` : le chemin complet du programme, ou 0 s'il est à chercher d'après le premier mot de cette ligne. Un nombre négatif s'il ne se lance pas.
private method(int) startProgram(path: int, line: int) {
    let about = take(136);                  // 104 octets sur la façon de le lancer, puis 24 sur ce qui a été lancé
    fillBytes(about, 0, 136);
    poke4(about, 104);
    // Il lit et écrit là où celui-ci lit et écrit, même sans terminal.
    poke4(about + 60, 0x100);
    for (let i, file in [IN, OUT, ERRORS]) {
        let known = if (askShort("GetFileType", [handleOf(file)]) == 0) handleOf(OUT) else handleOf(file);
        askShort("SetHandleInformation", [known, 1, 1]);
        poke(about + 80 + i * 8, known);
    }
    // Ctrl-C s'adresse à l'autre programme : celui-ci continue, pour pouvoir finir son travail.
    let ignore = calledByWindows("ignoreStop");
    askShort("SetConsoleCtrlHandler", [ignore, 1]);
    let flags = if (askShort("GetConsoleCP", []) == 0) 0x08000000 else 0;        // sans terminal ici, il n'en ouvre pas un
    let isStarted = askShort("CreateProcessW", [path, line, 0, 0, 1, flags, 0, 0, about, about + 104]) != 0;
    var code = 0;
    if (isStarted) {
        closeFile(peek(about + 112));
        askShort("WaitForSingleObject", [peek(about + 104), 0xFFFFFFFF]);
        askShort("GetExitCodeProcess", [peek(about + 104), room() + SCRATCH]);
        code = peek4(room() + SCRATCH);
        closeFile(peek(about + 104));
    }
    askShort("SetConsoleCtrlHandler", [ignore, 0]);
    give(about, 136);
    if (!isStarted) { return -1; }
    return match (code) {
        0xC0000005, 0xC00000FD => 139;      // accès interdit à la mémoire, ou pile pleine
        0xC000001D => 132;
        0xC000013A => 130;                  // Ctrl-C
        else => code & 0xFF;
    };
}
// Ouvre ce fichier, ce dossier ou cette adresse avec le programme habituel de l'utilisateur, comme un double-clic.
private method(bool) openOutside(what: int) {
    let start = Engine.textTop;
    let isAddress = isWebAddress(what);
    var isReady = if (isAddress) addAddress(what) else pathOf(what) != 0 && stateOf(pathOf(what)) != NO_FILE;
    if (!isAddress) { addText(what); }
    addChar(0);
    let name = if (isReady) wideOf(Engine.text + start) else 0;
    Engine.textTop = start;
    if (name == 0) { return false; }
    let whole = take(65536);
    if (!isAddress) {                       // un chemin complet : « calc » tout court serait cherché parmi les programmes
        let size = askShort("GetFullPathNameW", [name, 32000, whole, 0]);
        isReady = size > 0 && size < 32000;
    }
    let isOpen = isReady && askShort("shell32.ShellExecuteW", [0, 0, if (isAddress) name else whole, 0, 0, 1]) > 32;
    give(whole, 65536);
    dropWide(name);
    return isOpen;
}

private method(int) ignoreStop(what: int, b: int, c: int, d: int) { return if (what <= 1) 1 else 0; }

// Écrit la ligne de commande, de façon que l'autre programme retrouve exactement les mêmes arguments.
private method(bool) addCommand(program: int, args: int) {
    let count = peek(args + 16);
    let isScript = endsWithWords(program, ".bat") || endsWithWords(program, ".cmd");
    if (!addArgument(program, isScript)) { return false; }
    for (let i in 0..<count) {
        addChar(32);
        let arg = peek(peek(args + 32) + i * 8);
        if (pathOf(arg) == 0 || !addArgument(arg, isScript)) { return false; }
    }
    return true;
}
private method(bool) endsWithWords(s: int, end: string) { return sharedText(s).toLower().endsWith(end); }

private method(bool) addArgument(s: int, isScript: bool) {
    // Entre guillemets seulement s'il le faut : certains programmes, comme « cmd », ne les attendent pas partout.
    var isQuoted = peek(s + 16) == 0;
    for (let i in 0..<peek(s + 16)) {
        let c = peek1(s + 40 + i);
        if (c <= 34 && c != 33 || isScript && (c == 44 || c == 59 || c == 61)) { isQuoted = true; }
    }
    if (isQuoted) { addChar(34); }
    var slashes = 0;
    for (let i in 0..<peek(s + 16)) {
        let c = peek1(s + 40 + i);
        // Dans un « .bat », Windows relirait ces signes : l'argument pourrait lancer autre chose.
        if (isScript && (c == 34 || c == 37 || c == 38 || c == 60 || c == 62 || c == 94 || c == 124 || c == 33 || c < 32)) { return false; }
        if (c == 34) { for (let j in 0..slashes) { addChar(92); } }
        slashes = if (c == 92) slashes + 1 else 0;
        addBytes(s + 40 + i, 1);
    }
    if (isQuoted) {
        for (let j in 0..<slashes) { addChar(92); }
        addChar(34);
    }
    return true;
}
