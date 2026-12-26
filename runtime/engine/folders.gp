// --- Dossiers entiers -------------------------------------------------------------------------------------
// On descend d'un dossier ouvert à l'autre, sans jamais redonner de chemin : personne ne peut en remplacer un en cours de route. Un lien ne
// fait pas partie de ce qu'il désigne : l'effacer, le copier ou parcourir son dossier ne touche jamais à l'autre bout.
//
// Les noms sont gardés dans le texte en construction, qui peut changer d'adresse : on se souvient de leur place, pas de leur adresse.

private let HERE = -100;                    // pour le système : un chemin qui part du dossier du programme
private let OPEN_FOLDER = 0x90000;
private let OPEN_REAL_FOLDER = 0xB0000;     // échoue sur un lien
private let IS_LINK = 0xA000;
private let IS_REGULAR = 0x8000;
private let EXISTS = -17;
private let OTHER_DISK = -18;

private method(int) nameAt(at: int) { return Engine.text + at; }
private method(int) after(at: int) { return at + lengthOfC(nameAt(at)) + 1; }

// Ajoute au texte en construction ce qui s'y trouve déjà.
private method addAgain(at: int, count: int) {
    let to = openText(count);
    copyBytes(to, nameAt(at), count);
    Engine.textTop += count;
}

// Ajoute au texte en construction les noms de ce que contient ce dossier ouvert, chacun suivi d'un octet nul. Faux s'il est illisible.
private method(bool) addNames(file: int) {
    let part = take(32768);
    var count = system(217, file, part, 32768);
    while (count > 0) {
        var at = part;
        while (at < part + count) {
            let name = at + 19;
            let isSelf = peek1(name) == 46 && (peek1(name + 1) == 0 || peek1(name + 1) == 46 && peek1(name + 2) == 0);
            if (!isSelf) { addBytes(name, lengthOfC(name) + 1); }
            at += peek2(at + 16);
        }
        count = system(217, file, part, 32768);
    }
    give(part, 32768);
    return count == 0;
}

// Les noms de ce que contient un dossier, dans l'ordre de sort().
private method(int) folderNames(path: int, type: int) {
    let file = system(2, pathOf(path), OPEN_FOLDER, 0);
    if (file < 0) { return 0; }
    let list = newList(type, 0, 8);
    let start = Engine.textTop;
    let isRead = addNames(file);
    system(3, file, 0, 0);
    let end = Engine.textTop;
    var at = start;
    while (at < end) {
        let next = after(at);
        pushWord(list, textFromBytes(nameAt(at), next - at - 1));
        at = next;
    }
    Engine.textTop = start;
    if (!isRead) { release(list); return 0; }
    sortTexts(list, 8);
    return list;
}

// Les chemins de tous les fichiers de ce dossier et de ceux qu'il contient. Un dossier que l'on ne peut pas lire est sauté.
private method(int) allFiles(path: int, type: int) {
    let file = system(2, pathOf(path), OPEN_FOLDER, 0);
    if (file < 0) { return 0; }
    let list = newList(type, 0, 8);
    let start = Engine.textTop;
    addText(path);
    if (peek1(nameAt(Engine.textTop - 1)) != 47) { addChar(47); }
    let isRead = addFiles(file, start, list);
    system(3, file, 0, 0);
    Engine.textTop = start;
    if (!isRead) { release(list); return 0; }
    sortTexts(list, 8);
    return list;
}

// Le texte en construction finit, depuis `start`, par le chemin de ce dossier ouvert.
private method(bool) addFiles(folder: int, start: int, list: int) {
    let size = Engine.textTop - start;
    var at = Engine.textTop;
    let isRead = addNames(folder);
    let end = Engine.textTop;
    while (at < end) {
        let next = after(at);
        let state = stateIn(folder, nameAt(at), true);
        addAgain(start, size);
        addAgain(at, next - at - 1);
        if (isFolderState(state)) {
            let file = system(257, folder, nameAt(at), OPEN_REAL_FOLDER);       // échoue si c'est un lien
            addChar(47);
            if (file >= 0) { addFiles(file, end, list); system(3, file, 0, 0); }
        } else if (state >= 0) { pushWord(list, textFromBytes(nameAt(end), Engine.textTop - end)); }
        Engine.textTop = end;
        at = next;
    }
    return isRead;
}

// Ce que le système sait de ce nom dans un dossier ouvert, rangé dans STATE : sa sorte et ses droits, ou -1.
private method(int) stateIn(folder: int, name: int, isFollowed: bool) {
    let error = systemLong(262, folder, name, room() + STATE, if (isFollowed) 0 else 0x100, 0, 0);
    return if (error == 0) peek4(room() + STATE + 24) else -1;
}

// --- Effacer ---

// Efface ce dossier et tout ce qu'il contient. Refuse la racine, le dossier personnel et ceux qui le contiennent : un chemin mal construit ne
// doit pas pouvoir tout emporter.
private method(bool) removeWhole(path: int) { return removeFolderAt(path, false); }
private method(bool) removeFolderAt(path: int, isOurs: bool) {
    let start = Engine.textTop;
    var isDone = false;
    if (pathOf(path) != 0 && addEntry(path)) {
        let file = system(2, nameAt(start), OPEN_REAL_FOLDER, 0);
        if (file >= 0) {
            let isPrecious = holdsHome(file);
            if (!isPrecious) { emptyFolder(file, isOurs); }
            system(3, file, 0, 0);
            isDone = !isPrecious && system(84, nameAt(start), 0, 0) == 0;       // échoue s'il y reste quelque chose
        }
    }
    Engine.textTop = start;
    return isDone;
}

// Ajoute ce chemin au texte en construction, sans les « / » de la fin, qui suivraient un lien. Faux s'il ne désigne rien par un nom : « / »,
// « . », « .. ».
private method(bool) addEntry(path: int) {
    let start = Engine.textTop;
    addText(path);
    while (Engine.textTop > start && peek1(nameAt(Engine.textTop - 1)) == 47) { Engine.textTop--; }
    var from = Engine.textTop;
    while (from > start && peek1(nameAt(from - 1)) != 47) { from--; }
    let size = Engine.textTop - from;
    let isNamed = size > 2 || size > 0 && (peek1(nameAt(from)) != 46 || size == 2 && peek1(nameAt(from + 1)) != 46);
    addChar(0);
    return isNamed;
}

// Efface tout ce que contient ce dossier ouvert, ou ce qui peut l'être. `isOurs` : même ce qui est protégé, car on l'a
// créé, ou déjà copié.
private method emptyFolder(folder: int, isOurs: bool) {
    if (isOurs) { system(91, folder, 448, 0); }
    let start = Engine.textTop;
    addNames(folder);
    let end = Engine.textTop;
    var at = start;
    while (at < end) {
        removeIn(folder, at, isOurs);
        at = after(at);
    }
    Engine.textTop = start;
}

private method removeIn(folder: int, at: int, isOurs: bool) {
    let error = system(263, folder, nameAt(at), 0);
    if (error != -21 && error != -1) { return; }            // ni « c'est un dossier », ni « interdit »
    var file = system(257, folder, nameAt(at), OPEN_REAL_FOLDER);
    if (file == -13 && isOurs) {                    // interdit même de le lire
        system(268, folder, nameAt(at), 448);
        file = system(257, folder, nameAt(at), OPEN_REAL_FOLDER);
    }
    if (file >= 0) {
        emptyFolder(file, isOurs);
        system(3, file, 0, 0);
    }
    system(263, folder, nameAt(at), 0x200);         // vide, il s'efface même si l'on n'a pas pu l'ouvrir
}

// Ce dossier ouvert est-il le dossier personnel, ou l'un de ceux qui le contiennent ?
private method(bool) holdsHome(folder: int) {
    let home = findEnvironment("HOME");
    let file = if (home == 0) -1 else system(2, home, OPEN_FOLDER, 0);
    return holds(folder, if (file >= 0) file else system(2, cText("/"), OPEN_FOLDER, 0));
}

// `inside` est-il ce dossier, ou dans ce dossier ? On remonte jusqu'à la racine, dont le dossier du dessus est elle-même. Ferme `inside`.
private method(bool) holds(folder: int, inside: int) {
    if (system(5, folder, room() + STATE, 0) != 0) { system(3, inside, 0, 0); return true; }
    let disk = peek(room() + STATE);
    let number = peek(room() + STATE + 8);
    var file = inside;
    var lastDisk = -1;
    var lastNumber = -1;
    while (file >= 0 && system(5, file, room() + STATE, 0) == 0) {
        let d = peek(room() + STATE);
        let n = peek(room() + STATE + 8);
        let isIt = d == disk && n == number;
        if (isIt || d == lastDisk && n == lastNumber) { system(3, file, 0, 0); return isIt; }
        lastDisk = d;
        lastNumber = n;
        let up = system(257, file, cText(".."), OPEN_FOLDER | 0x200000);        // sans le lire : on n'en a pas toujours le droit
        system(3, file, 0, 0);
        file = up;
    }
    return true;                            // on ne sait pas : mieux vaut refuser
}

// --- Copier et déplacer ---

// Copie ce dossier et tout ce qu'il contient, avec les droits et les dates. Jamais par-dessus autre chose. En cas d'échec, il n'en reste rien.
private method(bool) copyWhole(source: int, target: int) {
    let to = pathOf(target);
    let from = system(2, pathOf(source), OPEN_FOLDER, 0);
    if (from < 0) { return false; }
    var isDone = false;
    if (to != 0 && system(83, to, 448, 0) == 0) {
        let made = system(2, to, OPEN_REAL_FOLDER, 0);
        // Copier un dossier dans lui-même ne finirait jamais.
        isDone = made >= 0 && !holds(from, system(2, to, OPEN_REAL_FOLDER, 0)) && copyInside(from, made);
        if (made >= 0) {
            if (!isDone) { emptyFolder(made, true); }
            system(3, made, 0, 0);
        }
        if (!isDone) { system(84, to, 0, 0); }
    }
    system(3, from, 0, 0);
    return isDone;
}

private method(bool) copyInside(from: int, to: int) {
    let start = Engine.textTop;
    var isDone = addNames(from);
    let end = Engine.textTop;
    var at = start;
    while (isDone && at < end) {
        isDone = copyIn(from, to, at);
        at = after(at);
    }
    Engine.textTop = start;
    if (!isDone || system(5, from, room() + STATE, 0) != 0) { return false; }
    let times = room() + SCRATCH;
    copyBytes(times, room() + STATE + 72, 32);
    system(91, to, peek4(room() + STATE + 24) & 511, 0);
    systemLong(280, to, 0, times, 0, 0, 0);
    return true;
}

private method(bool) copyIn(from: int, to: int, at: int) {
    let state = stateIn(from, nameAt(at), false);
    if (state < 0) { return false; }
    let kind = state & KIND_MASK;
    if (kind == IS_REGULAR) { return copyFileIn(from, nameAt(at), to, nameAt(at)); }
    if (kind == IS_LINK) {
        let part = take(4096);
        let count = systemLong(267, from, nameAt(at), part, 4095, 0, 0);
        if (count >= 0) { poke1(part + count, 0); }
        let isDone = count >= 0 && system(266, part, to, nameAt(at)) == 0;
        give(part, 4096);
        return isDone;
    }
    if (kind != IS_FOLDER || system(258, to, nameAt(at), 448) != 0) { return false; }      // un tube ou un appareil ne se copie pas
    let source = system(257, from, nameAt(at), OPEN_REAL_FOLDER);
    let target = system(257, to, nameAt(at), OPEN_REAL_FOLDER);
    let isDone = source >= 0 && target >= 0 && copyInside(source, target);
    if (source >= 0) { system(3, source, 0, 0); }
    if (target >= 0) { system(3, target, 0, 0); }
    return isDone;
}

// Change de nom ou de place, sans jamais rien remplacer. Certains disques ne savent pas le promettre : on regarde alors d'abord.
private method(int) renameTo(from: int, to: int) {
    let error = systemLong(316, HERE, from, HERE, to, 1, 0);
    if (error != -22 && error != -38) { return error; }
    return if (linkStateOf(to) < 0) system(82, from, to, 0) else EXISTS;
}

// Déplace un dossier, jamais un fichier. Vers un autre disque, l'original n'est effacé qu'une fois la copie complète.
private method(bool) moveWhole(source: int, target: int) {
    let from = pathOf(source);
    let to = pathOf(target);
    if (to == 0 || !isFolderState(linkStateOf(from))) { return false; }
    let error = renameTo(from, to);
    return error == 0 || error == OTHER_DISK && copyWhole(source, target) && removeFolderAt(source, true);
}

// --- Dossiers provisoires ---

// Se souvient de ce dossier, dont le chemin finit le texte en construction depuis `start` : il s'effacera à la fin du programme, quelle qu'elle
// soit. Chacun est rangé avec le suivant et la place qu'il occupe.
private method keepTemp(start: int) {
    let size = 16 + Engine.textTop - start;
    let at = take(size);
    poke(at + 8, size);
    copyBytes(at + 16, nameAt(start), size - 16);
    if (hasTasks()) { lock(SIGNALS); }
    poke(at, Shared.temps);
    Shared.temps = at;
    Shared.tidy = codeOf("removeTemps");
    if (hasTasks()) { unlock(SIGNALS); }
}

// Appelée une seule fois, juste avant la fin : un échec en chemin ne recommence rien.
private method(int) removeTemps(place: int) {
    var at = Shared.temps;
    Shared.temps = 0;
    Shared.tidy = 0;
    while (at != 0) {
        let file = system(2, at + 16, OPEN_REAL_FOLDER, 0);
        if (file >= 0) {                    // le programme a pu l'effacer lui-même, ou le déplacer
            emptyFolder(file, true);
            system(3, file, 0, 0);
            system(84, at + 16, 0, 0);
        }
        let next = peek(at);
        give(at, peek(at + 8));
        at = next;
    }
    return 0;
}

// --- Corbeille ---
// Celle du bureau, dont la forme est la même partout (freedesktop.org) : ce que l'on jette va dans « files », et « info » dit d'où il vient et
// quand. Il y en a une dans le dossier personnel, et une à la racine de chaque autre disque : rien n'est jamais recopié.

private method(bool) toTrash(path: int) {
    let start = Engine.textTop;
    let isDone = pathOf(path) != 0 && addEntry(path) && trash(start);
    Engine.textTop = start;
    return isDone;
}

private method(bool) trash(start: int) {
    let state = linkStateOf(nameAt(start));
    if (state < 0) { return false; }
    if (isFolderState(state)) {
        let file = system(2, nameAt(start), OPEN_REAL_FOLDER | 0x200000, 0);
        let isPrecious = file < 0 || holdsHome(file);
        if (file >= 0) { system(3, file, 0, 0); }
        if (isPrecious) { return false; }
    }
    // Le chemin complet : celui de son dossier, sans lien, puis son nom.
    let end = Engine.textTop - 1;
    var name = end;
    while (name > start && peek1(nameAt(name - 1)) != 47) { name--; }
    let whole = Engine.textTop;
    if (name == start) { addWords("."); } else { addAgain(start, name - start); }
    addChar(0);
    let folder = Engine.textTop;
    if (stateOf(nameAt(whole)) < 0) { return false; }
    let disk = peek(room() + STATE);
    if (!addRealPath(nameAt(whole))) { return false; }
    if (Engine.textTop - folder > 1) { addChar(47); }
    let last = Engine.textTop;
    addAgain(name, end - name);
    addChar(0);
    let top = Engine.textTop;
    if (addHomeTrash() && isOnDisk(top, disk)) { return throwInto(start, folder, last, top); }
    // Sur un autre disque : on remonte jusqu'à sa racine.
    var root = last;
    var up = last;
    while (up > folder) {
        let kept = peek1(nameAt(up));
        poke1(nameAt(up), 0);
        let isSame = stateOf(nameAt(folder)) >= 0 && peek(room() + STATE) == disk;
        poke1(nameAt(up), kept);
        if (!isSame) { break; }
        root = up;
        up--;
        while (up > folder && peek1(nameAt(up - 1)) != 47) { up--; }
    }
    Engine.textTop = top;
    return addDiskTrash(folder, root) && isOnDisk(top, disk) && throwInto(start, root, last, top);
}

// Ajoute le chemin de la corbeille du dossier personnel, suivi d'un octet nul.
private method(bool) addHomeTrash() {
    let data = findEnvironment("XDG_DATA_HOME");
    let home = findEnvironment("HOME");
    if (data != 0 && peek1(data) == 47) { addBytes(data, lengthOfC(data)); }
    else if (home != 0 && peek1(home) == 47) {
        addBytes(home, lengthOfC(home));
        addWords("/.local/share");
    } else { return false; }
    addWords("/Trash\0");
    return true;
}

// Celle d'un autre disque, dont la racine est ce chemin, de `folder` à `root` : « .Trash/1000 » si « .Trash » est prévu pour tous, ou « .Trash-1000 ».
private method(bool) addDiskTrash(folder: int, root: int) {
    let start = Engine.textTop;
    let user = system(102, 0, 0, 0);
    addAgain(folder, root - folder);
    addWords(".Trash\0");
    let state = linkStateOf(nameAt(start));
    Engine.textTop--;
    addChar(if (isFolderState(state) && (state & 512) != 0) 47 else 45);
    addInt(user);
    addChar(0);
    system(83, nameAt(start), 448, 0);
    return isFolderState(linkStateOf(nameAt(start))) && peek4(room() + STATE + 28) == user;      // personne d'autre ne doit pouvoir la lire
}

// La corbeille dont le chemin est là existe-t-elle, créée au besoin, sur ce disque ?
private method(bool) isOnDisk(at: int, disk: int) {
    return makePath(nameAt(at), 448) && stateOf(nameAt(at)) >= 0 && peek(room() + STATE) == disk;
}

// Met `source` dans la corbeille dont le chemin est à `top`. `path` : ce que « info » en retient, jusqu'à `top` ; `name` : son nom, qui le finit.
private method(bool) throwInto(source: int, path: int, name: int, top: int) {
    let size = Engine.textTop - 1 - top;
    if (!makePart(top, size, "/files\0") || !makePart(top, size, "/info\0")) { return false; }
    let content = Engine.textTop;
    addWords("[Trash Info]\nPath=");
    for (let i in path..<top - 1) { addEncoded(peek1(nameAt(i))); }
    addWords("\nDeletionDate=");
    addCurrentDate();
    addChar(10);
    let length = Engine.textTop - content;
    // Le nom qu'il y porte importe peu, s'il est libre : « info » garde le vrai.
    var kept = min(top - 1 - name, 200);
    while (kept < top - 1 - name && peek1(nameAt(name + kept)) >> 6 == 2) { kept--; }
    for (let n in 1..100_000) {
        let info = Engine.textTop;
        addThrown(top, size, "/info/", name, kept, n);
        addWords(".trashinfo\0");
        let place = Engine.textTop;
        addThrown(top, size, "/files/", name, kept, n);
        addChar(0);
        let file = system(2, nameAt(info), 0x800C1, 384);
        if (file >= 0) {
            let isWritten = writeBytesTo(file, nameAt(content), length);
            let error = if (system(3, file, 0, 0) == 0 && isWritten) renameTo(nameAt(source), nameAt(place)) else -5;
            if (error == 0) { return true; }
            system(87, nameAt(info), 0, 0);
            if (error != EXISTS) { return false; }
        } else if (file != EXISTS) { return false; }
        Engine.textTop = info;
    }
    return false;
}

private method(bool) makePart(top: int, size: int, name: string) {
    let start = Engine.textTop;
    addAgain(top, size);
    addWords(name);
    let isDone = makePath(nameAt(start), 448);
    Engine.textTop = start;
    return isDone;
}

private method addThrown(top: int, size: int, folder: string, name: int, kept: int, n: int) {
    addAgain(top, size);
    addWords(folder);
    addAgain(name, kept);
    if (n > 1) { addChar(46); addInt(n); }
}

// Comme dans une adresse web : %20 pour un espace.
private method addEncoded(c: int) {
    let isLetter = c >= 97 && c <= 122 || c >= 65 && c <= 90 || c >= 45 && c <= 57 || c == 95 || c == 126;      // de 45 à 57 : - . / et les chiffres
    if (isLetter) { addChar(c); return; }
    addChar(37);
    for (let digit in [c >> 4, c & 15]) { addChar(if (digit < 10) 48 + digit else 55 + digit); }
}

// 2026-12-26T20:05:41
private method addCurrentDate() {
    let date = take(56);
    currentDate(date);
    for (let part in [peek(date) / 100, peek(date) % 100]) { addTwoDigits(part); }
    for (let i in 1..5) {
        addChar(if (i < 3) 45 else if (i == 3) 84 else 58);
        addTwoDigits(peek(date + i * 8));
    }
    give(date, 56);
}
private method addTwoDigits(n: int) { addChar(48 + n / 10); addChar(48 + n % 10); }
