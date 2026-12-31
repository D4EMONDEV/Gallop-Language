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
private let C_THREAD = 64;                  // les suivantes, seulement avec des tâches
private let C_THREAD_START = 72;
private let C_THREAD_STACK = 80;
private let C_THREAD_ALONE = 88;

private method(int) callLibc(which: int, a: int, b: int, c: int, d: int) { return callC(peek(Shared.libc + which), a, b, c, d); }

private method openLibraries(libc: int) { Shared.libc = libc; watchLibraries(); }

// Ce qu'affichent Gallop et les bibliothèques passe par le même endroit, pour rester dans l'ordre.
private method printWithC(from: int, count: int) { callLibc(C_FWRITE, from, 1, count, peek(peek(Shared.libc + C_STDOUT))); }
private method flushC() { callLibc(C_FFLUSH, peek(peek(Shared.libc + C_STDOUT)), 0, 0, 0); }

private method(int) loadLibrary(name: string, where: string) {
    let library = callLibc(C_DLOPEN, addressOf(name) + TEXT, 2, 0, 0);
    if (library != 0) { return library; }
    let at = callLibc(C_DLERROR, 0, 0, 0, 0);
    let why = if (at == 0) "" else textAt(textFromC(at));
    if (at == 0 || why.startsWith(name) && why.contains("No such file")) { panic("La bibliothèque « ${name} » n'est pas installée sur cet ordinateur.", where); }
    panic("Je n'arrive pas à charger la bibliothèque « ${name} ».\nPourquoi : ${why}", where);
    return 0;
}

private method(int) findSymbol(library: int, file: string, name: string, where: string) {
    let at = callLibc(C_DLSYM, library, addressOf(name) + TEXT, 0, 0);
    if (at == 0) { panic("La bibliothèque « ${file} » de cet ordinateur ne contient pas « ${name} ».", where); }
    return at;
}

// Le pont : la bibliothèque que le compilateur C a faite des fichiers .h et .c de ce programme. Elle est dans l'exécutable, après sa taille ;
// Linux sait la charger depuis un fichier qui n'existe qu'en mémoire. Celui-ci reste ouvert, pour que gdb puisse la lire.
private method(int) loadBridge(block: int) {
    let size = peek(block);
    let me = system(CALL_ME, 0, 0, 0);
    var file = system(CALL_IN_MEMORY, addressOf("pont") + TEXT, 1, 0);       // memfd_create
    var library = 0;
    if (file >= 0 && writeBytesTo(file, block + 8, size)) { library = callLibc(C_DLOPEN, addressOf("/proc/${me}/fd/${file}") + TEXT, 2, 0, 0); }
    if (library == 0) {
        let why = lastFailure();
        let path = "/tmp/gallop-${me}.so";                      // certains systèmes refusent les programmes en mémoire
        file = systemLong(CALL_OPEN, HERE, addressOf(path) + TEXT, 0x800C2, 448, 0, 0);
        if (file >= 0 && writeBytesTo(file, block + 8, size)) { library = callLibc(C_DLOPEN, addressOf(path) + TEXT, 2, 0, 0); }
        if (file >= 0) { system(CALL_CLOSE, file, 0, 0); system(CALL_REMOVE, HERE, addressOf(path) + TEXT, 0); }
        if (library == 0) { reportBridge(if (why == "") lastFailure() else why); }
    }
    return callLibc(C_DLSYM, library, addressOf("gp_table") + TEXT, 0, 0);
}

private method(string) lastFailure() {
    let at = callLibc(C_DLERROR, 0, 0, 0, 0);
    return if (at == 0) "" else textAt(textFromC(at));
}

private method reportBridge(why: string) {
    let name = why.split(':')[0];
    if (name.contains(".so") && why.contains("No such file")) { panic("La bibliothèque « ${name} » n'est pas installée sur cet ordinateur.", null); }
    panic("Je n'arrive pas à charger le code C de ce programme.${if (why == "") "" else "\nPourquoi : " + why}", null);
}
