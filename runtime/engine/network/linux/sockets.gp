// --- Les sockets de Linux -------------------------------------------------------------------------------------
// Les méthodes de ce dossier ont chacune leur jumelle dans ../windows. En cas d'échec, elles renvoient le numéro de l'erreur, avec un signe moins.

private let SYSTEM = "Linux";
private let V6_FAMILY = 10;
private let CLOSES_IN_SILENCE = false;      // fermer une socket réveille toujours les tâches qui l'attendent
private let PORT_KEEPER = "réservé à l'administrateur ; prends-en un à partir de 1024";

// Une connexion, ou des messages. Ni l'une ni les autres n'attendent, ni ne passent à un autre programme.
private method(int) openSocket(isV6: bool, isUdp: bool) { return system(CALL_SOCKET, if (isV6) 10 else 2, if (isUdp) 0x80802 else 0x80801, 0); }
private method closeSocket(file: int) { system(CALL_CLOSE, file, 0, 0); }
private method shutSocket(file: int, how: int) { system(CALL_SHUT, file, how, 0); }        // 1 : on n'enverra plus rien ; 2 : ni ne recevra

private method setOption(file: int, level: int, option: int, value: int) {
    poke4(room() + SCRATCH, value);
    systemLong(CALL_SET_OPTION, file, level, option, room() + SCRATCH, 4, 0);
}
private method sendAtOnce(file: int) { setOption(file, 6, 1, 1); }      // sans attendre d'en avoir beaucoup à envoyer
private method prepareListener(file: int, isV6: bool, isUdp: bool) {
    if (isUdp) { setOption(file, 1, 6, 1); } else { setOption(file, 1, 2, 1); }        // écrire à tous ; reprendre le port aussitôt
    if (isV6) { setOption(file, 41, 26, 0); }
}

private method(int) connectSocket(file: int, at: int, size: int) { return system(CALL_CONNECT, file, at, size); }
private method(int) problemOf(file: int) {      // ce qui a empêché la connexion, ou 0
    poke4(room() + SCRATCH + 4, 4);
    systemLong(CALL_OPTION, file, 1, 4, room() + SCRATCH, room() + SCRATCH + 4, 0);
    return peek4(room() + SCRATCH);
}
private method(int) startListening(file: int, at: int, size: int, isUdp: bool) {
    let error = system(CALL_BIND, file, at, size);
    return if (error == 0 && !isUdp) system(CALL_LISTEN, file, 128, 0) else error;
}

// L'adresse de l'autre, ou la sienne, se range en `at`, qui a 32 octets.
private method(int) acceptSocket(file: int, at: int) {
    poke4(at + 28, 28);
    return systemLong(CALL_ACCEPT, file, at, at + 28, 0x80800, 0, 0);
}
private method(bool) findOwn(file: int, at: int) {
    poke4(at + 28, 28);
    return system(CALL_OWN_NAME, file, at, at + 28) == 0;
}
private method(bool) findPeer(file: int, at: int) {
    poke4(at + 28, 28);
    return system(CALL_PEER_NAME, file, at, at + 28) == 0;
}

private method(int) receivePart(file: int, to: int, most: int, at: int) {
    if (at != 0) { poke4(at + 28, 28); }
    return systemLong(CALL_RECEIVE, file, to, most, 0, at, if (at != 0) at + 28 else 0);
}
private method(int) sendPart(file: int, from: int, count: int, at: int, size: int) { return systemLong(CALL_SEND, file, from, count, 0x4000, at, size); }

// `limit` : en secondes, ou négatif pour attendre aussi longtemps qu'il le faut.
private method(int) pollOnce(at: int, count: int, limit: double) {
    if (limit < 0.0) { return systemLong(CALL_WATCH, at, count, 0, 0, 0, 0); }
    let time = room() + SCRATCH;
    poke(time, int(limit));
    poke(time + 8, min(ceil((limit - double(int(limit))) * 1e9), 999_999_999));
    return systemLong(CALL_WATCH, at, count, time, 0, 0, 0);
}

// La taille d'un fichier que l'on peut envoyer ; -1 s'il est introuvable, ou si c'est un dossier.
private method(int) readableSize(path: int) {
    let state = stateOf(pathOf(path));
    let size = peek(room() + STATE + 48);
    return if (state >= 0 && (state & KIND_MASK) == 0x8000 && system(CALL_CAN, HERE, pathOf(path), 4) == 0) size else -1;
}
