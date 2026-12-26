// --- Bibliothèques déjà compilées --------------------------------------------------------------------
// extern "libz.so.1" { ... } : le programme les charge en démarrant, avec les fonctions de la bibliothèque du C. Les adresses de celles-ci
// sont dans un petit tableau, que Linux remplit avant de lancer le programme : voir compiler/m_foreign.gp, qui en donne l'ordre.

private let C_DLOPEN = 0;
private let C_DLSYM = 8;
private let C_DLERROR = 16;
private let C_EXIT = 24;
private let C_FORK = 32;
private let C_FWRITE = 40;
private let C_FFLUSH = 48;
private let C_STDOUT = 56;

private method(int) callLibc(which: int, a: int, b: int, c: int, d: int) { return callC(peek(Engine.libc + which), a, b, c, d); }

private method openLibraries(libc: int) { Engine.libc = libc; }

// Ce qu'affichent Gallop et les bibliothèques passe par le même endroit, pour rester dans l'ordre.
private method printWithC(from: int, count: int) { callLibc(C_FWRITE, from, 1, count, peek(peek(Engine.libc + C_STDOUT))); }
private method flushC() { callLibc(C_FFLUSH, peek(peek(Engine.libc + C_STDOUT)), 0, 0, 0); }

private method(int) loadLibrary(name: string, where: string) {
    let library = callLibc(C_DLOPEN, addressOf(name) + 40, 2, 0, 0);
    if (library != 0) { return library; }
    let at = callLibc(C_DLERROR, 0, 0, 0, 0);
    let why = if (at == 0) "" else textAt(textFromC(at));
    if (at == 0 || why.startsWith(name) && why.contains("No such file")) { panic("la bibliothèque « ${name} » n'est pas installée sur cet ordinateur", where); }
    panic("la bibliothèque « ${name} » ne peut pas être chargée : ${why}", where);
    return 0;
}

private method(int) findSymbol(library: int, file: string, name: string, where: string) {
    let at = callLibc(C_DLSYM, library, addressOf(name) + 40, 0, 0);
    if (at == 0) { panic("la bibliothèque « ${file} » de cet ordinateur n'a pas « ${name} »", where); }
    return at;
}

private method(int) textFromC(at: int) { return textFromBytes(at, lengthOfC(at)); }

// `size` : le nombre d'octets, négatif s'il a un signe.
private method panicFit(v: int, size: int, what: string, where: string) {
    panic("${what} : ${v} n'entre pas dans un « ${if (size < 0) "int" else "uint"}${abs(size) * 8} »", where);
}

// Une copie de ce tableau de nombres, chacun sur moins de 8 octets.
private method(int) narrowItems(list: int, size: int, what: string, where: string) {
    let count = peek(list + 16);
    let from = peek(list + 32);
    let bytes = abs(size);
    let to = takeItems(count, bytes);
    let top = 1 << bytes * 8 - (if (size < 0) 1 else 0);
    let low = if (size < 0) -top else 0;
    for (let i in 0..<count) {
        let v = peek(from + i * 8);
        if (v < low || v >= top) { panicFit(v, size, what, where); }
        if (bytes == 4) { poke4(to + i * 4, v); } else if (bytes == 2) { poke2(to + i * 2, v); } else { poke1(to + i, v); }
    }
    return to;
}

// Ce que la bibliothèque en a fait revient dans le tableau, qui a pu changer de taille pendant l'appel.
private method widenItems(list: int, from: int, given: int, size: int) {
    let count = min(given, peek(list + 16));
    let to = peek(list + 32);
    let bytes = abs(size);
    let rest = 64 - bytes * 8;
    for (let i in 0..<count) {
        let v = if (bytes == 4) peek4(from + i * 4) else if (bytes == 2) peek2(from + i * 2) else peek1(from + i);
        poke(to + i * 8, if (size < 0) v << rest >> rest else v);
    }
}

// De la place pour `count` valeurs, à zéro ; il y en a toujours un peu, comme le veut le C.
private method(int) takeItems(count: int, size: int) {
    let room = max(timesSize(count, size), 8);
    let at = take(room);
    fillBytes(at, 0, room);
    return at;
}
private method giveItems(at: int, count: int, size: int) { give(at, max(timesSize(count, size), 8)); }

// Une erreur ne peut pas traverser le C, qui ne saurait rien en faire.
private method stopInC() {
    reportUncaught("une fonction appelée par le C");
    exitWith(101);
}
