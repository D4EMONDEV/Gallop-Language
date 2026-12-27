// --- Les fils, sous Linux -------------------------------------------------------------------------------------
// Chacun a une pile, puis ce que le programme principal a dans l'exécutable : voir compiler/m_elf.gp et ../tasks.gp.

private method(int) processors() {
    let size = system(204, 0, 128, room() + SCRATCH - 32);      // un bit par processeur que ce programme peut utiliser
    var count = 0;
    for (let i in 0..<size / 8) { count += countOnes(peek(room() + SCRATCH - 32 + i * 8)); }
    return max(count, 1);
}

private let STACK = 8_388_608;

private let GUARD = 65536;                  // personne n'y touche : une récursion infinie s'y arrête, au lieu d'abîmer le reste

private method(bool) startThread(t: int) {
    let size = peek(ownPlace() + OWN_SIZE);
    let stack = if (Shared.libc != 0) 0 else STACK;
    var place = Shared.places;
    if (place != 0) {
        Shared.places = peek(place + OWN_NEXT);
        Shared.placeCount--;
        while (true) {                      // son fil a rendu sa place juste avant de disparaître
            let life = peek4(place + OWN_LIFE);
            if (life == 0) { break; }
            systemLong(202, place + OWN_LIFE, 0, life, 0, 0, 0);
        }
        fillBytes(place, 0, size);
    } else {
        let at = systemLong(9, 0, stack + wholePages(size), 3, 0x4022, -1, 0);
        if (at < 0 && at > -4096) { return false; }
        if (stack > 0) { system(10, at, GUARD, 0); }
        place = at + stack;
    }
    poke(place + OWN_ADDRESS, place);
    poke(place + OWN_SIZE, size);
    poke(place + OWN_TASK, t);
    var isStarted = false;
    if (stack == 0) { isStarted = startWithC(place); }
    else {
        poke4(place + OWN_LIFE, 1);
        isStarted = spawn(place, place + OWN_LIFE, codeOf("workInThread"), place, stack + wholePages(size)) > 0;
    }
    if (!isStarted) { system(11, place - stack, stack + wholePages(size), 0); }
    return isStarted;
}

// Un programme qui se sert de bibliothèques laisse celle du C lancer ses fils : elles ont aussi ce qu'il leur faut.
private method(bool) startWithC(place: int) {
    return callLibc(C_THREAD, room() + SCRATCH, common() + THREADS, codeOf("workInThread"), place) << 32 == 0;
}

// Par où commence un fil. Renvoie la mémoire à rendre à Linux, ou 0.
private method(int) workInThread(place: int) {
    system(158, 0x1001, place, 0);          // gs : à partir d'ici, il retrouve ce qui lui appartient
    doTasks(peek(place + OWN_TASK));
    leaveMemory();
    let whole = wholePages(peek(place + OWN_SIZE));
    lock(TASKS);
    let isKept = Shared.placeCount < KEPT_PLACES;
    if (isKept) {
        poke(place + OWN_NEXT, Shared.places);
        Shared.places = place;
        Shared.placeCount++;
    }
    unlock(TASKS);
    if (isKept) { return 0; }
    if (Shared.libc == 0) { return place - STACK; }
    system(11, place, whole, 0);
    return 0;
}

private method prepareThreads() {           // une seule fois, avec la première tâche
    if (Shared.mostAwake > 0) { return; }
    Shared.mostAwake = max(4 * processors(), 32);
    Shared.watch = if (processors() > 1) WATCH else 0;
    if (Shared.libc == 0) { return; }
    callLibc(C_THREAD_START, common() + THREADS, 0, 0, 0);
    callLibc(C_THREAD_STACK, common() + THREADS, STACK, 0, 0);
    callLibc(C_THREAD_ALONE, common() + THREADS, 1, 0, 0);
}

// Ce qui réveille une tâche occupée à attendre le réseau : un fichier que l'on surveille en même temps.
private method(int) openAlarm() { return system(290, 0, 0x80800, 0); }          // eventfd
private method dropAlarm(file: int) { closeFile(file); }
private method ringAlarm(file: int) {
    poke(room() + SCRATCH, 1);
    system(1, file, room() + SCRATCH, 8);
}
