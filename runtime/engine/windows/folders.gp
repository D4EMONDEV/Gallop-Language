// --- Dossiers entiers, sous Windows ----------------------------------------------------------------------------
// Tant qu'un dossier est ouvert par holdFolder, personne ne peut le remplacer par un autre ni par un lien. Un lien ne fait pas partie de ce qu'il
// désigne : l'effacer, le copier ou parcourir son dossier ne touche jamais à l'autre bout.
//
// Un dossier que l'on parcourt est ici la place, dans le texte en construction, d'un chemin qui finit par « / » : Windows cherche par chemin.

private let EXISTS = 183;
private let FOUND_SIZE = 592;               // ce que Windows dit de chaque nom trouvé : ses réglages, puis son nom à 44

// L'adresse d'une liste de Windows, ou -1 s'il n'existe pas. Le premier nom est déjà trouvé, rangé juste après.
private method(int) openFolder(path: int) {
    if (path == 0 || peek1(path) == 0) { return -1; }
    let start = Engine.textTop;
    addBytes(path, lengthOfC(path));
    addWords("/*\0");
    let at = openSearch(Engine.text + start);
    Engine.textTop = start;
    return at;
}
private method(int) openSearch(pattern: int) {
    let at = take(FOUND_SIZE + 8);
    let name = widePath(pattern);
    let search = ask("FindFirstFileW", [name, at + 8]);
    dropWide(name);
    if (search == -1) { give(at, FOUND_SIZE + 8); return -1; }
    poke(at, search);
    return at;
}
private method closeFolder(folder: int) {
    askShort("FindClose", [peek(folder)]);
    give(folder, FOUND_SIZE + 8);
}

// Ajoute au texte en construction les noms de ce que contient ce dossier, chacun suivi d'un octet nul. Faux s'il devient illisible.
private method(bool) addNames(folder: int) {
    while (true) {
        let name = folder + 8 + 44;
        let isSelf = peek2(name) == 46 && (peek2(name + 2) == 0 || peek2(name + 2) == 46 && peek2(name + 4) == 0);
        if (!isSelf) { addWide(name, wideLength(name)); addChar(0); }
        if (askShort("FindNextFileW", [peek(folder), folder + 8]) == 0) { return lastError() == 18; }
    }
}

// Le texte en construction finit, depuis `start`, par le chemin de ce dossier.
private method(bool) addFiles(folder: int, start: int, list: int) {
    let size = Engine.textTop - start;
    var at = Engine.textTop;
    let isRead = addNames(folder);
    let end = Engine.textTop;
    while (at < end) {
        let next = after(at);
        addAgain(start, size);
        addAgain(at, next - at - 1);
        addChar(0);
        let state = stateOf(nameAt(end));
        Engine.textTop--;
        if (!isFolderState(state)) {
            if (state != NO_FILE && canOpen(end)) { pushWord(list, textFromBytes(nameAt(end), Engine.textTop - end)); }
        } else if ((state & IS_LINK) == 0) {
            addWords("/*\0");
            let inside = openSearch(nameAt(end));
            Engine.textTop -= 2;
            if (inside != -1) { addFiles(inside, end, list); closeFolder(inside); }
        }
        Engine.textTop = end;
        at = next;
    }
    return isRead;
}

// Un lien vers ce qui n'existe plus n'est pas un fichier.
private method(bool) canOpen(at: int) {
    if ((peek4(room() + STATE) & IS_LINK) == 0) { return true; }
    addChar(0);
    let file = openNamed(nameAt(at), 0, 3, ANY_KIND);
    Engine.textTop--;
    if (file < 0) { return false; }
    closeFile(file);
    return true;
}

// Ouvre ce dossier sans suivre un lien, et le garde à sa place ; -1 si c'est un lien, ou autre chose.
private method(int) holdFolder(path: int) {
    let name = widePath(path);
    let file = ask("CreateFileW", [name, 0x81, 3, 0, 3, ANY_KIND | 0x00200000, 0]);
    dropWide(name);
    if (file == -1) { return -1; }
    let isRight = askShort("GetFileInformationByHandle", [file, room() + STATE]) != 0
        && (peek4(room() + STATE) & (IS_FOLDER | IS_LINK)) == IS_FOLDER;
    if (isRight) { return file; }
    closeFile(file);
    return -1;
}

// --- Dossiers provisoires ---

private method addTempRoot() {
    let part = take(1024);
    let size = askShort("GetTempPathW", [510, part]);
    addWidePath(part, size - 1);            // sans le « \ » de la fin
    give(part, 1024);
}
private method(int) makeOwnFolder(path: int) { return if (createFolderAt(path)) 0 else lastFolderError(path); }
private method(int) lastFolderError(path: int) { return if (stateOf(path) != NO_FILE) EXISTS else 1; }

// Efface ce dossier que le programme a créé, et tout ce qu'il contient.
private method removeOwn(path: int) {
    let start = Engine.textTop;
    addBytes(path, lengthOfC(path) + 1);
    let file = holdFolder(nameAt(start));
    if (file != -1) {
        emptyFolder(start);
        closeFile(file);
        removeEmpty(nameAt(start));
    }
    Engine.textTop = start;
}

// --- Effacer ---

// Efface ce dossier et tout ce qu'il contient. Refuse la racine, le dossier personnel et ceux qui le contiennent : un chemin mal construit ne
// doit pas pouvoir tout emporter.
private method(bool) removeWhole(path: int) {
    let start = Engine.textTop;
    var isDone = false;
    if (pathOf(path) != 0 && addEntry(path)) {
        let file = holdFolder(nameAt(start));
        if (file != -1) {
            let isPrecious = holdsHome(file);
            if (!isPrecious) { emptyFolder(start); }
            closeFile(file);
            isDone = !isPrecious && removeEmpty(nameAt(start));         // échoue s'il y reste quelque chose
        }
    }
    Engine.textTop = start;
    return isDone;
}

// Ajoute ce chemin au texte en construction, sans les « / » de la fin. Faux s'il ne désigne rien par un nom : « / », « . », « .. », « C: ».
private method(bool) addEntry(path: int) {
    let start = Engine.textTop;
    addText(path);
    while (Engine.textTop > start && isSeparator(peek1(nameAt(Engine.textTop - 1)))) { Engine.textTop--; }
    var from = Engine.textTop;
    while (from > start && !isSeparator(peek1(nameAt(from - 1)))) { from--; }
    let size = Engine.textTop - from;
    let isNamed = (size > 2 || size > 0 && (peek1(nameAt(from)) != 46 || size == 2 && peek1(nameAt(from + 1)) != 46))
        && peek1(nameAt(Engine.textTop - 1)) != 58;
    addChar(0);
    return isNamed;
}
private method(bool) isSeparator(c: int) { return c == 47 || c == 92; }

// Efface tout ce que contient le dossier dont le chemin finit le texte en construction, depuis `start`, ou ce qui peut l'être.
private method emptyFolder(start: int) {
    let size = Engine.textTop - 1 - start;
    let folder = openFolder(nameAt(start));
    if (folder == -1) { return; }
    var at = Engine.textTop;
    addNames(folder);
    closeFolder(folder);
    let end = Engine.textTop;
    while (at < end) {
        let next = after(at);
        addAgain(start, size);
        addChar(47);
        addAgain(at, next - at);
        removeAny(end);
        Engine.textTop = end;
        at = next;
    }
}

private method removeAny(at: int) {
    let state = stateOf(nameAt(at));
    if (!isFolderState(state)) { removeNamed(nameAt(at)); return; }
    if ((state & IS_LINK) == 0) {
        let file = holdFolder(nameAt(at));
        if (file == -1) { return; }
        emptyFolder(at);
        closeFile(file);
    }
    if ((state & IS_READ_ONLY) != 0) {
        let name = widePath(nameAt(at));
        askShort("SetFileAttributesW", [name, state & ~IS_READ_ONLY]);
        dropWide(name);
    }
    removeEmpty(nameAt(at));
}

// Ce dossier ouvert est-il le dossier personnel, ou l'un de ceux qui le contiennent ? Dans le doute, oui.
private method(bool) holdsHome(folder: int) {
    let home = findVariable("USERPROFILE");
    return home == 0 || holds(folder, home);
}

// Ce chemin mène-t-il à ce dossier ouvert, ou dans ce dossier ? Windows écrit toujours un même chemin de la même façon.
private method(bool) holds(folder: int, inside: int) {
    let start = Engine.textTop;
    let isKnown = addPathOf(folder);
    addChar(47);
    let size = Engine.textTop - start;
    let other = Engine.textTop;
    let isFound = addRealPath(inside);
    addChar(47);
    let isInside = Engine.textTop - other >= size && sameStart(nameAt(start), nameAt(other), size);
    Engine.textTop = start;
    return !isKnown || !isFound || isInside;
}

// --- Copier et déplacer ---

// Copie ce dossier et tout ce qu'il contient, avec les dates. Jamais par-dessus autre chose. En cas d'échec, il n'en reste rien.
private method(bool) copyWhole(source: int, target: int) {
    if (pathOf(source) == 0 || pathOf(target) == 0) { return false; }
    let start = Engine.textTop;
    addText(source);
    addChar(0);
    let to = Engine.textTop;
    addText(target);
    while (Engine.textTop > to + 1 && isSeparator(peek1(nameAt(Engine.textTop - 1)))) { Engine.textTop--; }
    addChar(0);
    var isDone = false;
    let from = openNamed(nameAt(start), 0, 3, ANY_KIND);
    if (from != -1 && isFolderState(stateOf(nameAt(start))) && createFolderAt(nameAt(to))) {
        isDone = !holds(from, nameAt(to)) && copyInside(start, to);         // copier un dossier dans lui-même ne finirait jamais
        if (!isDone) { removeOwn(nameAt(to)); }
    }
    if (from != -1) { closeFile(from); }
    Engine.textTop = start;
    return isDone;
}

// D'un chemin à l'autre, tous deux dans le texte en construction.
private method(bool) copyInside(from: int, to: int) {
    let start = Engine.textTop;
    let folder = openFolder(nameAt(from));
    if (folder == -1) { return false; }
    var isDone = addNames(folder);
    closeFolder(folder);
    let end = Engine.textTop;
    var at = start;
    while (isDone && at < end) {
        let next = after(at);
        for (let base in [from, to]) {
            addAgain(base, lengthOfC(nameAt(base)));
            addChar(47);
            addAgain(at, next - at);
        }
        isDone = copyOne(end, after(end));
        Engine.textTop = end;
        at = next;
    }
    Engine.textTop = start;
    if (isDone) { copyDates(nameAt(from), nameAt(to)); }
    return isDone;
}

private method(bool) copyOne(from: int, to: int) {
    let state = stateOf(nameAt(from));
    if (state == NO_FILE) { return false; }
    if ((state & IS_LINK) == 0) {
        if (!isFolderState(state)) { return copyPath(nameAt(from), nameAt(to)); }
        let name = widePath(nameAt(to));
        let isMade = askShort("CreateDirectoryW", [name, 0]) != 0;
        dropWide(name);
        return isMade && copyInside(from, to);
    }
    // Un lien reste un lien. Windows n'en laisse pas créer à tout le monde.
    let source = widePath(nameAt(from));
    let target = widePath(nameAt(to));
    let isDone = askShort("CopyFileExW", [source, target, 0, 0, 0, 0x801]) != 0;
    dropWide(source);
    dropWide(target);
    return isDone;
}

private method copyDates(from: int, to: int) {
    if (stateOf(from) == NO_FILE) { return; }
    let dates = room() + STATE + 4;
    let file = openNamed(to, 0x100, 3, ANY_KIND);
    if (file == -1) { return; }
    askShort("SetFileTime", [file, dates, dates + 8, dates + 16]);
    closeFile(file);
}

// Déplace un dossier, jamais un fichier. Vers un autre disque, l'original n'est effacé qu'une fois la copie complète.
private method(bool) moveWhole(source: int, target: int) {
    if (pathOf(target) == 0) { return false; }
    let state = stateOf(pathOf(source));
    if (!isFolderState(state) || (state & IS_LINK) != 0) { return false; }
    if (moveNamed(pathOf(source), pathOf(target), 0)) { return true; }
    return lastError() == 17 && copyWhole(source, target) && removeWhole(source);
}

// --- Corbeille ---
// Celle de Windows. Une clé USB ou un dossier du réseau n'en a pas : Windows effacerait pour de bon, et l'on préfère alors refuser.

private method(bool) toTrash(path: int) {
    let start = Engine.textTop;
    var isDone = false;
    if (pathOf(path) != 0 && addEntry(path)) {
        let state = stateOf(nameAt(start));
        var isPrecious = state == NO_FILE;
        if (isFolderState(state) && (state & IS_LINK) == 0) {
            let file = holdFolder(nameAt(start));
            isPrecious = file == -1 || holdsHome(file);
            if (file != -1) { closeFile(file); }
        }
        isDone = !isPrecious && throwAway(nameAt(start));
    }
    Engine.textTop = start;
    return isDone;
}

private method(bool) throwAway(path: int) {
    let name = wideOf(path);
    let whole = take(65536);                // le chemin complet, puis deux zéros : Windows accepte ici une liste
    fillBytes(whole, 0, 65536);
    let size = askShort("GetFullPathNameW", [name, 32000, whole, 0]);
    dropWide(name);
    var isDone = false;
    if (size > 3 && size < 260) {
        let root = room() + SCRATCH;
        for (let i in 0..2) { poke2(root + i * 2, peek2(whole + i * 2)); }
        poke2(root + 6, 0);
        if (peek2(whole + 2) == 58 && askShort("GetDriveTypeW", [root]) == 3) {
            let about = take(56);
            fillBytes(about, 0, 56);
            poke4(about + 8, 3);            // effacer
            poke(about + 16, whole);
            poke2(about + 32, 0x0454);      // dans la corbeille, sans rien demander ni afficher
            isDone = askShort("shell32.SHFileOperationW", [about]) == 0 && peek4(about + 36) == 0 && stateOf(path) == NO_FILE;
            give(about, 56);
        }
    }
    give(whole, 65536);
    return isDone;
}
