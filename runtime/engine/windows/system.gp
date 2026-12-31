// --- Ce que le moteur demande à Windows -----------------------------------------------------------------------
// Les méthodes de ce dossier ont chacune leur jumelle dans ../linux : le reste du moteur les appelle sans savoir où il est.
//
// Windows n'a pas d'appels numérotés comme Linux : ses fonctions sont dans des bibliothèques, que compiler/m_pe.gp lui demande de charger avec
// le programme. Il écrit les textes par groupes de 16 bits : ceux du programme sont traduits à l'aller et au retour.

extern "machine" {
    // Appelle cette fonction : « WriteFile », qui est dans kernel32, ou « ws2_32.send ». Les arguments s'écrivent sur place.
    private method(int) ask(name: string, args: int[]);
    private method(int) askShort(name: string, args: int[]);        // de même, si elle répond par un nombre de 32 bits
    private method(int) askAt(code: int, args: int[]);              // de même, pour la fonction qui est à cette adresse
    private method(int) calledByWindows(name: string);              // l'adresse de cette méthode du moteur, que Windows peut appeler
}

private method(int) lastError() { return askShort("GetLastError", []); }

// La raison du dernier échec avec un fichier, sous le numéro qu'elle a sous Linux.
private method(int) fileProblem() {
    let error = lastError();
    return match (error) {
        2, 3, 15, 53, 67, 123, 161, 206 => 2;       // ce chemin n'existe pas
        5, 19 => 13;                                // accès refusé
        4 => 24;                                    // trop de fichiers ouverts
        8, 14 => 12;                                // mémoire insuffisante
        32, 33 => 16;                               // un autre programme s'en sert
        39, 112 => 28;                              // le disque est plein
        else => error;
    };
}

// --- Mémoire ---

// De nouvelles pages, remplies de zéros ; 0 s'il n'y en a plus.
private method(int) askPages(size: int) { return ask("VirtualAlloc", [0, size, 0x3000, 4]); }
private method returnPages(at: int, size: int) { ask("VirtualFree", [at, 0, 0x8000]); }
// Windows ne sait pas agrandir une place : le moteur la recopie.
private method(int) stretchPages(at: int, old: int, wanted: int) { return 0; }

// --- Textes ---

// Ce texte du système, qui finit par un octet nul, écrit par groupes de 16 bits. À rendre avec dropWide ; 0 donne 0.
private method(int) wideOf(at: int) {
    if (at == 0) { return 0; }
    let size = lengthOfC(at) + 1;
    let room = 8 + size * 2;                // au plus un groupe par octet
    let to = take(room);
    poke(to, room);
    askShort("MultiByteToWideChar", [65001, 0, at, size, to + 8, size]);
    return to + 8;
}
private method dropWide(at: int) { if (at != 0) { give(at - 8, peek(at - 8)); } }

private method(int) wideLength(at: int) {
    var n = 0;
    while (peek2(at + n * 2) != 0) { n++; }
    return n;
}

// Ajoute ces `count` groupes au texte en construction.
private method addWide(at: int, count: int) {
    if (count == 0) { return; }
    let to = openText(count * 3);
    Engine.textTop += askShort("WideCharToMultiByte", [65001, 0, at, count, to, count * 3, 0, 0]);
}
// De même pour un chemin : Windows sépare les dossiers par « \ », et Gallop par « / » comme partout.
private method addWidePath(at: int, count: int) {
    let start = Engine.textTop;
    addWide(at, count);
    for (let i in start..<Engine.textTop) { if (peek1(Engine.text + i) == 92) { poke1(Engine.text + i, 47); } }
}

// Un chemin pour Windows. Au-delà de 260 lettres, il ne le lit que complet et précédé de « \\?\ ».
private method(int) widePath(path: int) {
    let name = wideOf(path);
    if (name == 0 || wideLength(name) < 240) { return name; }
    let room = 65536 + 16;
    let to = take(room);
    poke(to, room);
    let whole = to + 8;
    let size = askShort("GetFullPathNameW", [name, 32000, whole + 8, 0]);
    if (size <= 0 || size >= 32000 || peek2(whole + 8) == 92) { give(to, room); return name; }      // déjà ainsi, ou sur un autre ordinateur
    dropWide(name);
    for (let i, c in [92, 92, 63, 92]) { poke2(whole + i * 2, c); }
    return whole;
}

// --- Fichiers ouverts ---
// Les trois premiers n'ont pas de numéro fixe : ceux-ci les désignent.

private let IN = -10;
private let OUT = -11;
private let ERRORS = -12;

private method(int) handleOf(file: int) { return if (file >= -12 && file <= -10) ask("GetStdHandle", [file]) else file; }

// Combien d'octets ont été lus ou écrits ; 0 à la fin, et un nombre négatif après un échec.
private method(int) readPart(file: int, to: int, most: int) {
    if (file == IN && isScreen(IN)) { return readKeyboard(to, most); }
    let count = room() + SCRATCH;
    poke(count, 0);
    if (askShort("ReadFile", [handleOf(file), to, min(most, 1 << 30), count, 0]) != 0) { return peek4(count); }
    return if (lastError() == 109) 0 else -1;       // l'autre bout du tube est fermé
}

private method(int) writePart(file: int, from: int, count: int) {
    if (file < 0 && isScreen(file)) { return writeScreen(file, from, count); }
    if (file == ERRORS && Shared.trouble != 0) { keepTrouble(from, count); return count; }
    let done = room() + SCRATCH;
    poke(done, 0);
    return if (askShort("WriteFile", [handleOf(file), from, min(count, 1 << 30), done, 0]) != 0) peek4(done) else -1;
}
private method(bool) closeFile(file: int) { return askShort("CloseHandle", [file]) != 0; }

private method(bool) isScreen(file: int) { return askShort("GetConsoleMode", [handleOf(file), room() + SCRATCH]) != 0; }

// Le terminal de Windows veut lui aussi des groupes de 16 bits, sans quoi les accents dépendent des réglages de chacun.
private method(int) writeScreen(file: int, from: int, count: int) {
    let handle = handleOf(file);
    let mode = peek4(room() + SCRATCH);
    if ((mode & 4) == 0) { askShort("SetConsoleMode", [handle, mode | 5]); }        // les couleurs, écrites avec « \u{1B}[ »
    var size = min(count, 8192);
    if (size < count) { while (size > 8000 && (peek1(from + size) & 0xC0) == 0x80) { size--; } }        // sans couper une lettre
    let part = take(size * 2);
    let groups = askShort("MultiByteToWideChar", [65001, 0, from, size, part, size]);
    let isWritten = askShort("WriteConsoleW", [handle, part, groups, room() + SCRATCH, 0]) != 0;
    give(part, size * 2);
    return if (isWritten) size else -1;
}

private method(int) readKeyboard(to: int, most: int) {
    let groups = min(most / 3, 8192);
    let part = take(groups * 2);
    let got = room() + SCRATCH;
    poke(got, 0);
    let isRead = askShort("ReadConsoleW", [handleOf(IN), part, groups, got, 0]) != 0;
    let count = peek4(got);
    // Ctrl-Z, puis Entrée : la fin de ce que l'on tape.
    let isEnd = !isRead || count == 0 || peek2(part) == 26;
    let size = if (isEnd) 0 else askShort("WideCharToMultiByte", [65001, 0, part, count, to, most, 0, 0]);
    give(part, groups * 2);
    return size;
}

private let SHARED_ALL = 7;                 // les autres programmes peuvent lire ce fichier, y écrire et l'effacer, comme sous Linux
private let ANY_KIND = 0x02000000;          // aussi un dossier

// -1 si ce fichier ne peut pas être ouvert.
private method(int) openToRead(path: int) {
    let file = openNamed(pathOf(path), 0x80000000, 3, 0x80);
    return if (file == -13 && isFolder(path)) -21 else file;
}
private method(int) openToWrite(path: int, isAppend: bool) {
    if (isFolder(path)) { return -21; }
    loadReaders();
    // 4 : en ajoutant à la fin, quoi que fassent les autres. Un fichier remplacé garde ses réglages.
    return openNamed(pathOf(path), if (isAppend) 0x100004 else 0x40000000, if (isAppend) 4 else 2, 0x80);
}
private method(int) openNamed(path: int, rights: int, how: int, flags: int) {
    if (path == 0) { return -2; }
    let name = widePath(path);
    let file = ask("CreateFileW", [name, rights, SHARED_ALL, 0, how, flags, 0]);
    let problem = if (file == -1) fileProblem() else 0;
    dropWide(name);
    return if (problem != 0) -problem else file;
}

// La taille de ce fichier ouvert ; -1 si l'on ne sait pas.
private method(int) sizeOfOpen(file: int) {
    return if (askShort("GetFileSizeEx", [file, room() + STATE]) != 0) peek(room() + STATE) else -1;
}
private method(int) regularSize(file: int) { return if (askShort("GetFileType", [file]) == 1) sizeOfOpen(file) else -1; }
// Faux si l'on ne peut pas sauter, comme dans un tube.
private method(bool) skipTo(file: int, place: int) {
    return askShort("GetFileType", [file]) == 1 && askShort("SetFilePointerEx", [file, place, 0, 0]) != 0;
}

// --- Le reste ---

private method fillRandom(to: int) {        // 8 octets
    if (askShort("bcrypt.BCryptGenRandom", [0, to, 8, 2]) != 0) { panic("Le système ne me donne pas de nombre au hasard.", null); }
}

private method sleepFor(time: double) {
    let timer = ask("CreateWaitableTimerExW", [0, 0, 2, 0x1F0003]);     // précis ; avant Windows 10, une pause l'est à 15 millièmes près
    if (timer == 0) { ask("Sleep", [min(ceil(time * 1000.0), 0x7FFFFFFF)]); return; }
    let at = room() + SCRATCH;
    poke(at, -ceil(time * 1e7));
    askShort("SetWaitableTimer", [timer, at, 0, 0, 0, 0]);
    askShort("WaitForSingleObject", [timer, 0xFFFFFFFF]);
    closeFile(timer);
}

private method quit(code: int) {
    keepOpen();
    if (code & 0xFF != 0) { showTrouble(); }
    if (Shared.isFull || Engine.isAtFault) { ask("TerminateProcess", [-1, code & 0xFF]); }
    ask("ExitProcess", [code & 0xFF]);
    stop();
}
private method sleepForever() { while (true) { ask("Sleep", [0xFFFFFFFF]); } }

// Lancé d'un double-clic, un programme a un terminal pour lui seul, qui se fermerait avant que l'on ait pu lire ce qu'il affiche.
private method keepOpen() {
    if (askShort("GetConsoleProcessList", [room() + SCRATCH, 1]) != 1 || ask("GetConsoleWindow", []) == 0 || !isScreen(IN) || !isScreen(OUT)) { return; }
    askShort("FlushConsoleInputBuffer", [handleOf(IN)]);        // d'abord : une touche tapée dès que la question s'affiche compte
    let text = "\nAppuie sur Entrée pour fermer.";
    writeBytesTo(OUT, addressOf(text) + TEXT, textSize(addressOf(text)));
    let part = take(1024);
    readKeyboard(part, 1024);
    give(part, 1024);
}

// --- Attendre, avec des tâches : voir tasks.gp ---

// Dort tant que ces 4 octets valent `value`, ou que rien ne le réveille.
private method waitWhile(at: int, value: int) {
    let old = room() + SCRATCH;
    poke4(old, value);
    askShort("api-ms-win-core-synch-l1-2-0.WaitOnAddress", [at, old, 4, 0xFFFFFFFF]);
}
// De même, mais pas plus longtemps que `time`, en secondes. Vrai si ce temps est passé.
private method(bool) waitAtMost(at: int, value: int, time: double) {
    let old = room() + SCRATCH;
    poke4(old, value);
    if (askShort("api-ms-win-core-synch-l1-2-0.WaitOnAddress", [at, old, 4, min(ceil(time * 1000.0), 0x7FFFFFFF)]) != 0) { return false; }
    return lastError() == 1460;
}
private method wakeOne(at: int) { ask("api-ms-win-core-synch-l1-2-0.WakeByAddressSingle", [at]); }
