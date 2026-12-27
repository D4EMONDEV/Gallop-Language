// --- Les fils, sous Windows -----------------------------------------------------------------------------------
// Windows donne à chacun sa pile. Ce qui lui appartient a sa place à part, dont un registre garde l'adresse : voir OWNER, dans compiler/m_x64.gp.

private let STACK = 8_388_608;

private method(int) processors() { return max(askShort("GetActiveProcessorCount", [0xFFFF]), 1); }

private method(bool) startThread(t: int) {
    let size = peek(ownPlace() + OWN_SIZE);
    var place = Shared.places;
    if (place != 0) {
        Shared.places = peek(place + OWN_NEXT);
        Shared.placeCount--;
        let last = peek(place + OWN_LIFE);  // son fil a rendu sa place juste avant de disparaître
        askShort("WaitForSingleObject", [last, 0xFFFFFFFF]);
        closeFile(last);
        fillBytes(place, 0, size);
    } else {
        place = askPages(wholePages(size));
        if (place == 0) { return false; }
    }
    poke(place + OWN_ADDRESS, place);
    poke(place + OWN_SIZE, size);
    poke(place + OWN_TASK, t);
    let thread = ask("CreateThread", [0, STACK, calledByWindows("workInThread"), place, 0x10000, 0]);
    if (thread == 0) { returnPages(place, wholePages(size)); return false; }
    poke(place + OWN_LIFE, thread);         // le verrou des tâches est pris : le fil ne peut pas encore avoir fini
    return true;
}

private method(int) workInThread(place: int, b: int, c: int, d: int) {
    poke4(room() + SCRATCH, 65536);
    askShort("SetThreadStackGuarantee", [room() + SCRATCH]);
    doTasks(peek(place + OWN_TASK));
    leaveMemory();
    lock(TASKS);
    let isKept = Shared.placeCount < KEPT_PLACES;
    if (isKept) {
        poke(place + OWN_NEXT, Shared.places);
        Shared.places = place;
        Shared.placeCount++;
    }
    unlock(TASKS);
    if (!isKept) {
        closeFile(peek(place + OWN_LIFE));
        returnPages(place, 0);
    }
    return 0;
}

private method prepareThreads() {           // une seule fois, avec la première tâche
    if (Shared.mostAwake > 0) { return; }
    Shared.mostAwake = max(4 * processors(), 32);
    Shared.watch = if (processors() > 1) WATCH else 0;
}

// Ce qui réveille une tâche occupée à attendre le réseau.
// Windows ne sait attendre ensemble que des sockets : c'en est donc une, reliée à elle-même, où l'on enverra un octet.
private method(int) openAlarm() {
    startSockets();
    let bell = ask("ws2_32.WSASocketW", [2, 2, 0, 0, 0, 0x81]);
    if (bell == -1) { return -1; }
    let at = room() + SCRATCH;
    poke(at, 2 | 0x0100007F << 32);         // 127.0.0.1, par le port que Windows voudra
    poke(at + 8, 0);
    poke4(at + 16, 16);
    let isReady = askShort("ws2_32.bind", [bell, at, 16]) == 0 && askShort("ws2_32.getsockname", [bell, at, at + 16]) == 0
        && askShort("ws2_32.connect", [bell, at, 16]) == 0;
    if (!isReady) { dropAlarm(bell); }
    return if (isReady) bell else -1;
}
private method ringAlarm(bell: int) { askShort("ws2_32.send", [bell, room() + SCRATCH, 1, 0]); }
private method dropAlarm(bell: int) { askShort("ws2_32.closesocket", [bell]); }

// Windows veut que l'on annonce que l'on se servira du réseau.
private method startSockets() {
    if (Shared.isNetworkReady) { return; }
    let about = take(512);
    askShort("ws2_32.WSAStartup", [0x0202, about]);         // plusieurs fois ne gêne pas
    give(about, 512);
    Shared.isNetworkReady = true;
}
