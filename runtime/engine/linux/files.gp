// --- Fichiers et programmes, sous Linux ---------------------------------------------------------------------

private let IS_FOLDER = 0x4000;

private let KIND_MASK = 0xF000;

// Ce que le système sait de ce fichier, rangé dans STATE. Renvoie sa sorte et ses droits, ou -1.
private method(int) stateOf(path: int) { return if (systemLong(CALL_LOOK, HERE, path, room() + STATE, 0, 0, 0) == 0) peek4(room() + STATE + STATE_KIND) else -1; }

private method(int) linkStateOf(path: int) { return if (systemLong(CALL_LOOK, HERE, path, room() + STATE, 0x100, 0, 0) == 0) peek4(room() + STATE + STATE_KIND) else -1; }

private method(bool) isFolderState(state: int) { return state >= 0 && (state & KIND_MASK) == IS_FOLDER; }

private method(bool) isFolder(path: int) { return isFolderState(stateOf(pathOf(path))); }

private method(bool) isFile(path: int) {
    let state = stateOf(pathOf(path));
    return state >= 0 && !isFolderState(state);
}

private method(int?) sizeOfFile(path: int) { return if (isFile(path)) peek(room() + STATE + 48) else null; }

private method(bool) removeFile(path: int) { return system(CALL_REMOVE, HERE, pathOf(path), 0) == 0; }

private method(bool) removeFolder(path: int) { return system(CALL_REMOVE, HERE, pathOf(path), 0x200) == 0; }

// Permet de lancer ce fichier à tous ceux qui peuvent le lire.
private method(bool) allowRunning(path: int) {
    let state = stateOf(pathOf(path));
    return state >= 0 && (state & KIND_MASK) == 0x8000 && system(CALL_RIGHTS, HERE, pathOf(path), state & 4095 | (state & 292) >> 2) == 0;
}

// Peut-on le lancer ?
private method(bool) canRun(path: int) {
    let state = stateOf(pathOf(path));
    return state >= 0 && (state & KIND_MASK) == 0x8000 && system(CALL_CAN, HERE, pathOf(path), 1) == 0;
}

private method(bool) isLinkAt(path: int) {
    let state = linkStateOf(pathOf(path));
    return state >= 0 && (state & KIND_MASK) == 0xA000;
}

private method(bool) makePath(at: int, rights: int) {
    if (at == 0 || peek1(at) == 0) { return false; }
    var i = 1;
    while (peek1(at + i) != 0) {
        if (peek1(at + i) == 47) {
            poke1(at + i, 0);
            system(CALL_MAKE_FOLDER, HERE, at, rights);      // un échec se verra au dossier suivant
            poke1(at + i, 47);
        }
        i++;
    }
    return system(CALL_MAKE_FOLDER, HERE, at, rights) == 0 || isFolderState(stateOf(at));
}

// Copie octet par octet, avec les mêmes droits et la même date : c'est parfois tout ce qui dit de quand est un fichier. Jamais par-dessus un
// autre fichier, même créé entre-temps.
private method(bool) copyPath(from: int, to: int) { return copyFileIn(HERE, from, HERE, to); }

// De même, entre deux dossiers ouverts.
private method(bool) copyFileIn(folder: int, from: int, other: int, to: int) {
    let state = stateIn(folder, from, true);
    if (state < 0 || isFolderState(state)) { return false; }
    let times = room() + SCRATCH;
    copyBytes(times, room() + STATE + 72, 32);
    let input = system(CALL_OPEN, folder, from, 0x80000);
    if (input < 0) { return false; }
    let output = systemLong(CALL_OPEN, other, to, 0x800C1, state & 511, 0, 0);
    if (output < 0) { system(CALL_CLOSE, input, 0, 0); return false; }
    let part = take(65536);
    var isCopied = true;
    while (isCopied) {
        let count = system(CALL_READ, input, part, 65536);
        if (count == -4) { continue; }
        if (count == 0) { break; }
        isCopied = count > 0 && writeBytesTo(output, part, count);
    }
    give(part, 65536);
    if (isCopied) { systemLong(CALL_DATE, output, 0, times, 0, 0, 0); }
    system(CALL_CLOSE, input, 0, 0);
    isCopied = system(CALL_CLOSE, output, 0, 0) == 0 && isCopied;
    if (!isCopied) { system(CALL_REMOVE, other, to, 0); }           // il est à nous, et incomplet
    return isCopied;
}

private method(bool) copy(from: int, to: int) { return pathOf(from) != 0 && pathOf(to) != 0 && copyPath(pathOf(from), pathOf(to)); }

// Déplace un fichier, jamais un dossier. Un lien échoue si la destination existe, alors que renommer l'écraserait.
private method(bool) move(source: int, target: int) {
    let from = pathOf(source);
    let to = pathOf(target);
    let state = linkStateOf(from);
    if (to == 0 || state < 0 || isFolderState(state)) { return false; }
    let error = systemLong(CALL_LINK, HERE, from, HERE, to, 0, 0);
    var isAdded = error == 0;
    if (error == -18) { isAdded = copyPath(from, to); }     // vers un autre disque
    else if (!isAdded && error != -17 && linkStateOf(to) < 0) { return systemLong(CALL_RENAME, HERE, from, HERE, to, 0, 0) == 0; }     // une clé USB ne connaît pas les liens
    if (isAdded && system(CALL_REMOVE, HERE, from, 0) != 0) {
        system(CALL_REMOVE, HERE, to, 0);
        return false;
    }
    return isAdded;
}

// Met un fichier à la place d'un autre, d'un seul coup : à aucun moment il ne manque, même si l'ordinateur s'éteint.
private method(bool) replace(source: int, target: int) {
    let from = pathOf(source);
    let state = linkStateOf(from);
    if (state < 0 || isFolderState(state)) { return false; }
    let file = systemLong(CALL_OPEN, HERE, from, 0x80000, 0, 0, 0);
    if (file >= 0) {                        // ce qu'il contient doit être sur le disque avant qu'il ne prenne la place de l'autre
        system(CALL_SAVE, file, 0, 0);
        system(CALL_CLOSE, file, 0, 0);
    }
    return systemLong(CALL_RENAME, HERE, from, HERE, pathOf(target), 0, 0) == 0;
}

// L'ajoute au texte en construction. Faux s'il n'existe pas.
private method(bool) addRealPath(path: int) {
    let file = systemLong(CALL_OPEN, HERE, path, 0x280000, 0, 0, 0);                // sans l'ouvrir vraiment
    if (file < 0) { return false; }
    let start = Engine.textTop;
    addWords("/proc/self/fd/${file}\0");
    let to = openText(4096);                // peut déplacer le texte en construction : son adresse se demande après
    let count = systemLong(CALL_POINTED, HERE, Engine.text + start, to, 4096, 0, 0);
    if (count > 0) { copyBytes(Engine.text + start, to, count); }
    Engine.textTop = start + max(count, 0);
    system(CALL_CLOSE, file, 0, 0);
    return count > 0;
}

// L'adresse de ce que vaut cette variable du système, ou 0.
private method(int) findEnvironment(name: string) {
    let s = addressOf(name);
    let size = textSize(s);
    var at = Shared.stack + peek(Shared.stack) * 8 + 16;
    while (peek(at) != 0) {
        if (sameStart(peek(at), s + TEXT, size) && peek1(peek(at) + size) == 61) { return peek(at) + size + 1; }
        at += 8;
    }
    return 0;
}

// Ce programme-ci recevra SIGTERM quand s'arrêtera celui qui l'a lancé, même tué net.
private method stopWithParent() { system(CALL_CONTROL, 1, 15, 0); }

// Lance un programme et attend sa fin. Renvoie son code, ou 128 + le numéro du signal qui l'a arrêté, comme le font les terminaux ; rien s'il
// n'a pas pu être lancé.
private method(int?) launch(program: int, args: int) {
    flushOutput();                          // ce qui a déjà été affiché passe avant ce qu'affichera l'autre programme
    let count = peek(args + 16) + 2;
    let list = take(count * 8);
    var isValid = pathOf(program) != 0;
    poke(list, program + TEXT);
    for (let i in 1..<count - 1) {
        let arg = peek(peek(args + 32) + i * 8 - 8);
        if (pathOf(arg) == 0) { isValid = false; }
        poke(list + i * 8, arg + TEXT);
    }
    poke(list + count * 8 - 8, 0);
    let pipe = room() + SCRATCH;
    if (!isValid || system(CALL_PIPE, pipe, 0x80000, 0) != 0) { give(list, count * 8); return null; }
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
            systemLong(CALL_SIGNAL, signal, none, old + i * 32, 8, 0, 0);
        }
    }
    Shared.running++;
    if (hasTasks()) { unlock(SIGNALS); lock(MEMORY); }      // personne ne doit être en train de prendre de la mémoire : la copie l'attendrait
    let child = systemLong(CALL_CLONE, 17, 0, 0, 0, 0, 0);
    if (hasTasks()) { unlock(MEMORY); }
    if (child == 0) {
        for (let i in 0..1) {
            fillBytes(none, 0, 32);
            if (peek(old + i * 32) != 1) { systemLong(CALL_SIGNAL, i + 2, none, 0, 8, 0, 0); }
        }
        if (peek(common() + TIED) != 0) { stopWithParent(); }
        runInstead(program, list);
        writeBytesTo(writing, list, 1);     // seulement s'il n'a pas pu être lancé
        system(CALL_QUIT, 127, 0, 0);         // sans rien terminer de ce qui appartient au programme
    }
    system(CALL_CLOSE, writing, 0, 0);
    var isStarted = child > 0;
    if (isStarted) {
        var got = system(CALL_READ, reading, pipe, 1);
        while (got == -4) { got = system(CALL_READ, reading, pipe, 1); }
        if (got > 0) { isStarted = false; }
        while (systemLong(CALL_WAIT, child, pipe, 0, 0, 0, 0) == -4) {}
    }
    let status = peek4(pipe);
    system(CALL_CLOSE, reading, 0, 0);
    if (hasTasks()) { lock(SIGNALS); }
    Shared.running--;
    if (Shared.running == 0) { for (let i, signal in [2, 3, 17]) { systemLong(CALL_SIGNAL, signal, old + i * 32, 0, 8, 0, 0); } }
    if (hasTasks()) { unlock(SIGNALS); }
    give(list, count * 8);
    if (!isStarted) { return null; }
    return if ((status & 127) != 0) 128 + (status & 127) else status >> 8 & 255;
}

// Ouvre ce fichier, ce dossier ou cette adresse avec le programme habituel de l'utilisateur, que connaît xdg-open.
private method(bool) openOutside(what: int) {
    let start = Engine.textTop;
    var isReady = true;
    if (isWebAddress(what)) { isReady = addAddress(what); }
    else {
        isReady = stateOf(pathOf(what)) >= 0;
        if (peek1(what + TEXT) != 47) { addWords("./"); }         // « -x.jpg » ou « http:notes » ne sont que des noms de fichiers
        addText(what);
    }
    addChar(0);
    let isOpen = isReady && handOver(Engine.text + start);
    Engine.textTop = start;
    return isOpen;
}

// Lance xdg-open, qui rend la main dès qu'il a trouvé un programme. Parfois il devient ce programme : passé trois secondes, on ne l'attend plus.
private method(bool) handOver(what: int) {
    let list = room() + SCRATCH;
    poke(list, cText("xdg-open"));
    poke(list + 8, what);
    poke(list + 16, 0);
    if (hasTasks()) { lock(MEMORY); }
    let child = systemLong(CALL_CLONE, 17, 0, 0, 0, 0, 0);
    if (hasTasks()) { unlock(MEMORY); }
    if (child == 0) {
        system(CALL_APART, 0, 0, 0);               // à part : un Ctrl-C dans ce terminal ne le concerne pas
        let nowhere = systemLong(CALL_OPEN, HERE, cText("/dev/null"), 2, 0, 0, 0);
        for (let file in 0..2) { system(CALL_COPY_FILE, nowhere, file, 0); }
        for (let signal in [2, 3, 13, 17]) { let none = room() + STATE; fillBytes(none, 0, 32); systemLong(CALL_SIGNAL, signal, none, 0, 8, 0, 0); }
        runInstead(addressOf("xdg-open"), list);
        system(CALL_QUIT, 127, 0, 0);
    }
    if (child < 0) { return false; }
    let status = room() + SCRATCH;
    for (let turn in 1..300) {
        let got = systemLong(CALL_WAIT, child, status, 1, 0, 0, 0);
        if (got == child) { return peek4(status) == 0; }
        if (got < 0 && got != -4) { return true; }      // SIGCHLD ignoré : le système ne dit pas comment il a fini
        waitFor(0.01);
    }
    return true;
}

// Remplace ce programme par celui-là, cherché dans les dossiers de PATH si son nom n'en donne pas. Ne revient qu'en cas d'échec.
private method runInstead(program: int, list: int) {
    let environment = Shared.stack + peek(Shared.stack) * 8 + 16;
    if (containsText(program, addressOf("/"))) { system(CALL_RUN, program + TEXT, list, environment); return; }
    if (textSize(program) == 0) { return; }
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
        system(CALL_RUN, Engine.text + start, list, environment);
        Engine.textTop = start;
        if (peek1(at) == 0) { return; }
        at++;
    }
}
