// --- Ce que le moteur demande à Linux -------------------------------------------------------------------------
// Les méthodes de ce dossier ont chacune leur jumelle dans ../windows : le reste du moteur les appelle sans savoir où il est.

extern "machine" {
    private method(int) system(number: int, a: int, b: int, c: int);    // demande quelque chose à Linux
    private method(int) systemLong(number: int, a: int, b: int, c: int, d: int, e: int, f: int);
}

// --- Mémoire ---

private method(bool) isRefused(at: int) { return at < 0 && at > -4096; }

// De nouvelles pages, remplies de zéros ; 0 s'il n'y en a plus.
private method(int) askPages(size: int) {
    let at = systemLong(CALL_PAGES, 0, size, 3, 0x22, -1, 0);            // mmap
    if (isRefused(at)) { return 0; }
    if (size >= 4 << 20) { system(CALL_ADVISE, at, size, 14); }       // des pages de 2 Mo, s'il y en a : MADV_HUGEPAGE
    return at;
}
private method returnPages(at: int, size: int) { system(CALL_RETURN_PAGES, at, size, 0); }     // munmap

// La même place, plus grande ou plus petite, peut-être ailleurs ; 0 si le système ne sait pas faire.
private method(int) stretchPages(at: int, old: int, wanted: int) {
    let moved = systemLong(CALL_STRETCH, at, old, wanted, 1, 0, 0);       // mremap
    return if (isRefused(moved)) 0 else moved;
}

// --- Fichiers ouverts ---

private let IN = 0;
private let OUT = 1;
private let ERRORS = 2;

// Combien d'octets ont été lus ou écrits ; 0 à la fin, et un nombre négatif après un échec.
private method(int) readPart(file: int, to: int, most: int) {
    while (true) {
        let count = system(CALL_READ, file, to, most);
        if (count != -4) { return count; }      // interrompu par un signal
    }
}
private method(int) writePart(file: int, from: int, count: int) {
    while (true) {
        let done = system(CALL_WRITE, file, from, count);
        if (done != -4) { return done; }
    }
}
private method(bool) closeFile(file: int) { return system(CALL_CLOSE, file, 0, 0) == 0; }

private method(bool) isScreen(file: int) { return system(CALL_SETTINGS, file, 0x5401, room() + SCRATCH) == 0; }

// -1 si ce fichier ne peut pas être ouvert.
private method(int) openToRead(path: int) { return systemLong(CALL_OPEN, HERE, pathOf(path), 0x80000, 0, 0, 0); }
private method(int) openToWrite(path: int, isAppend: bool) {
    loadReaders();
    return systemLong(CALL_OPEN, HERE, pathOf(path), if (isAppend) 0x80441 else 0x80241, 438, 0, 0);
}

// La taille de ce fichier ouvert ; -1 si l'on ne sait pas, et -2 si c'est un dossier, qui s'ouvre mais ne se lit pas.
private method(int) sizeOfOpen(file: int) {
    if (system(CALL_LOOK_OPEN, file, room() + STATE, 0) != 0) { return -1; }
    return if (isFolderState(peek4(room() + STATE + STATE_KIND))) -2 else peek(room() + STATE + 48);
}
// De même, mais -1 aussi pour ce qui n'est pas un vrai fichier.
private method(int) regularSize(file: int) {
    let size = sizeOfOpen(file);
    return if (size < 0 || peek4(room() + STATE + STATE_KIND) & KIND_MASK == 0x8000) size else -1;
}
// Faux si l'on ne peut pas sauter, comme dans un tube.
private method(bool) skipTo(file: int, place: int) { return system(CALL_SKIP, file, place, 0) >= 0; }

// --- Le reste ---

private method begin(stack: int) {
    Shared.stack = stack;
    let spare = askPages(SPARE);
    if (spare != 0) { giveSpareStack(spare); watchFault(11); }
}

// --- La pile est pleine ---
// Linux envoie alors un signal, comme pour tout accès interdit à la mémoire. Il appelle faultFound sur une autre pile, puisque la première n'a
// plus de place : chaque fil a la sienne.

private let SPARE = 131072;

private method giveSpareStack(spare: int) {
    let at = room() + STATE;
    poke(at, spare);
    poke(at + 8, 0);
    poke(at + 16, SPARE);
    system(CALL_SPARE_STACK, at, 0, 0);
}

private method watchFault(signal: int) {
    let at = room() + STATE;
    // Même pendant qu'il est appelé (0x40000000), puisque plusieurs tâches peuvent déborder en même temps ; sur la pile que l'on vient de donner
    // (0x08000000), avec ce qu'il faut savoir de la faute (4). x86-64 exige le reste, qui ne sert que pour revenir.
    poke(at, codeOf("faultFound"));
    poke(at + 8, 0x4C000004);
    poke(at + 16, codeOf("faultFound"));
    poke(at + 24, 0);
    systemLong(CALL_SIGNAL, signal, at, 0, 8, 0, 0);
}
// Celles qu'une bibliothèque peut faire en plus : s'arrêter d'elle-même, diviser par zéro...
private method watchLibraries() { for (let signal in [4, 6, 7, 8]) { watchFault(signal); } }


private method faultFound(signal: int, what: int, state: int) {
    if (Engine.isAtFault) { dieOf(signal); }            // en voulant parler de la première
    Engine.isAtFault = true;
    let place = peek(what + 16);                        // l'adresse interdite, et où en était la pile
    let top = peek(state + STACK_POINTER);
    if (signal == 11 && place > top - 65536 && place < top + STACK) {
        stopOthers();
        // Ce qui est juste au-dessus n'est peut-être pas encore à nous ; plus haut, si.
        let from = (place | 7) + 1 + 65536;
        panicDeep(from, if (Engine.task == 0) min(from + 1_048_576, Shared.stack) else from + 1_048_576);
    }
    stopOthers();
    flushOutput();                                      // ce que le programme a affiché attend peut-être encore
    let at = peek(state + STACK_POINTER + 8);           // l'instruction en cours : dans le programme lui-même, ou dans une bibliothèque ?
    if (Engine.called != 0 && !(at >= 0x400000 && at < 0x40000000)) { panicForeign(signal); }
    dieOf(signal);
}

// Celui qui a lancé le programme dira de quelle faute il s'agit.
private method dieOf(signal: int) {
    let at = room() + STATE;
    fillBytes(at, 0, 32);
    systemLong(CALL_SIGNAL, signal, at, 0, 8, 0, 0);
    system(CALL_KILL, system(CALL_ME, 0, 0, 0), signal, 0);
}

private method fillRandom(to: int) {        // 8 octets
    if (system(CALL_RANDOM, to, 8, 0) != 8) { panic("Le système ne me donne pas de nombre au hasard.", null); }
}

private method sleepFor(time: double) {
    let at = room() + SCRATCH;
    poke(at, int(time));
    poke(at + 8, min(ceil((time - double(int(time))) * 1e9), 999_999_999));
    while (system(CALL_SLEEP, at, at, 0) == -4) {}  // un signal ne raccourcit pas la pause
}

private method quit(code: int) {
    system(CALL_QUIT, code & 0xFF, 0, 0);
    stop();
}
// Pour un fil qui n'a plus rien à faire, pendant que le programme s'arrête.
private method sleepForever() { while (true) { systemLong(CALL_WATCH, 0, 0, 0, 0, 0, 0); } }

// --- Attendre, avec des tâches : voir tasks.gp ---

// Dort tant que ces 4 octets valent `value`, ou que rien ne le réveille.
private method waitWhile(at: int, value: int) { systemLong(CALL_SLEEP_WHILE, at, 128, value, 0, 0, 0); }         // futex
// De même, mais pas plus longtemps que `time`, en secondes. Vrai si ce temps est passé.
private method(bool) waitAtMost(at: int, value: int, time: double) {
    let to = room() + SCRATCH;
    poke(to, int(time));
    poke(to + 8, min(ceil((time - double(int(time))) * 1e9), 999_999_999));
    return systemLong(CALL_SLEEP_WHILE, at, 128, value, to, 0, 0) == -110;
}
private method wakeOne(at: int) { system(CALL_SLEEP_WHILE, at, 129, 1); }
