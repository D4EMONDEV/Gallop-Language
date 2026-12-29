// --- Les sockets de Windows -----------------------------------------------------------------------------------
// Les méthodes de ce dossier ont chacune leur jumelle dans ../linux. En cas d'échec, elles renvoient le numéro que l'erreur a sous Linux, avec un
// signe moins.

private let SYSTEM = "Windows";
private let V6_FAMILY = 23;
private let CLOSES_IN_SILENCE = true;       // fermer une socket ne réveille pas les tâches qui l'attendent
private let PORT_KEEPER = "déjà utilisé, ou réservé par Windows ; prends-en un autre";

private method(int) socketProblem() { return linuxNumber(askShort("ws2_32.WSAGetLastError", [])); }
private method(int) linuxNumber(error: int) {
    return match (error) {
        10004 => 4;
        10013 => 13;
        10014, 10022 => 22;
        10024 => 24;
        10035 => 11;
        10036 => 115;
        10040 => 90;
        10047 => 97;
        10048 => 98;
        10049 => 99;
        10050 => 100;
        10051 => 101;
        10053, 10054 => 104;
        10055 => 12;
        10058 => 32;
        10060 => 110;
        10061 => 111;
        10064, 10065 => 113;
        else => error;
    };
}
private method(int) answerOf(result: int) { return if (result < 0) -socketProblem() else result; }

// Une connexion, ou des messages. Ni l'une ni les autres n'attendent, ni ne passent à un autre programme.
private method(int) openSocket(isV6: bool, isUdp: bool) {
    startSockets();
    let file = ask("ws2_32.WSASocketW", [if (isV6) 23 else 2, if (isUdp) 2 else 1, 0, 0, 0, 0x81]);
    if (file == -1) { return -socketProblem(); }
    neverWait(file);
    if (isUdp) {                            // sans quoi un message envoyé à personne ferait échouer la réception du suivant
        let at = room() + SCRATCH;
        poke4(at, 0);
        askShort("ws2_32.WSAIoctl", [file, 0x9800000C, at, 4, 0, 0, at + 8, 0, 0]);
    }
    return file;
}
private method neverWait(file: int) {
    poke4(room() + SCRATCH, 1);
    askShort("ws2_32.ioctlsocket", [file, 0x8004667E, room() + SCRATCH]);
}
private method closeSocket(file: int) { askShort("ws2_32.closesocket", [file]); }
private method shutSocket(file: int, how: int) { askShort("ws2_32.shutdown", [file, how]); }        // 1 : on n'enverra plus rien ; 2 : ni ne recevra

private method setOption(file: int, level: int, option: int, value: int) {
    poke4(room() + SCRATCH, value);
    askShort("ws2_32.setsockopt", [file, level, option, room() + SCRATCH, 4]);
}
private method sendAtOnce(file: int) { setOption(file, 6, 1, 1); }      // sans attendre d'en avoir beaucoup à envoyer
private method prepareListener(file: int, isV6: bool, isUdp: bool) {
    // Écrire à tous ; ou ne pas partager ce port, ce que Windows permettrait. Un port quitté peut toujours servir aussitôt.
    if (isUdp) { setOption(file, 0xFFFF, 32, 1); } else { setOption(file, 0xFFFF, -5, 1); }
    if (isV6) { setOption(file, 41, 27, 0); }
}

private method(int) connectSocket(file: int, at: int, size: int) {
    if (if (size == 28) peek(at + 8) == 0 && peek(at + 16) == 1 << 56 else peek1(at + 4) == 127) { neverInsist(file); }
    let result = answerOf(askShort("ws2_32.connect", [file, at, size]));
    return if (result == NOT_NOW) STARTED else result;
}
// Windows redemande plusieurs fois à une adresse qui refuse. Pendant deux secondes, même si c'est celle de cet ordinateur, où la réponse est sûre.
private method neverInsist(file: int) {
    let at = room() + SCRATCH;
    poke4(at, 0xFE00FE);
    askShort("ws2_32.WSAIoctl", [file, 0x98000011, at, 4, 0, 0, at + 8, 0, 0]);
}
private method(int) problemOf(file: int) {      // ce qui a empêché la connexion, ou 0
    let at = room() + SCRATCH;
    poke4(at, 0);
    poke4(at + 4, 4);
    askShort("ws2_32.getsockopt", [file, 0xFFFF, 0x1007, at, at + 4]);
    return linuxNumber(peek4(at));
}
private method(int) startListening(file: int, at: int, size: int, isUdp: bool) {
    let error = answerOf(askShort("ws2_32.bind", [file, at, size]));
    return if (error == 0 && !isUdp) answerOf(askShort("ws2_32.listen", [file, 128])) else error;
}

// L'adresse de l'autre, ou la sienne, se range en `at`, qui a 32 octets.
private method(int) acceptSocket(file: int, at: int) {
    poke4(at + 28, 28);
    let other = ask("ws2_32.accept", [file, at, at + 28]);
    if (other == -1) { return -socketProblem(); }
    neverWait(other);
    askShort("SetHandleInformation", [other, 1, 0]);        // pour elle seule, pas pour les programmes que l'on lancera
    return other;
}
private method(bool) findOwn(file: int, at: int) {
    poke4(at + 28, 28);
    return askShort("ws2_32.getsockname", [file, at, at + 28]) == 0;
}
private method(bool) findPeer(file: int, at: int) {
    poke4(at + 28, 28);
    return askShort("ws2_32.getpeername", [file, at, at + 28]) == 0;
}

private method(int) receivePart(file: int, to: int, most: int, at: int) {
    if (at != 0) { poke4(at + 28, 28); }
    return answerOf(askShort("ws2_32.recvfrom", [file, to, most, 0, at, if (at != 0) at + 28 else 0]));
}
private method(int) sendPart(file: int, from: int, count: int, at: int, size: int) {
    // Une connexion prendrait tout d'un coup, aussi long que ce soit, et garderait le reste en mémoire.
    return answerOf(askShort("ws2_32.sendto", [file, from, if (at == 0) min(count, 65536) else count, 0, at, size]));
}

// Attend, comme « poll » sous Linux. Windows a aussi le sien, qui jusqu'en 2020 oubliait de dire qu'une connexion avait échoué : « select » le dit,
// dans la troisième de ses listes. Une liste commence par son nombre de sockets.
private method(int) pollOnce(at: int, count: int, limit: double) {
    let size = 8 + count * 8;
    let lists = take(size * 3);
    for (let k in 0..2) { poke(lists + k * size, 0); }
    for (let i in 0..<count) {
        let file = peek4(at + i * 8);
        poke2(at + i * 8 + 6, 0);
        if (file >= 0x80000000) { continue; }               // -1 : aucune
        if (peek2(at + i * 8 + 4) == CAN_READ) { addToList(lists, file); }
        else { addToList(lists + size, file); addToList(lists + 2 * size, file); }
    }
    var ready = 0;
    if (peek(lists) + peek(lists + size) == 0) { sleepFor(max(limit, 0.0)); }       // rien à attendre, que le temps
    else {
        let time = room() + SCRATCH;
        poke4(time, floor(limit));
        poke4(time + 4, floor((limit - floor(limit)) * 1e6));
        ready = answerOf(askShort("ws2_32.select", [0, lists, lists + size, lists + 2 * size, if (limit < 0.0) 0 else time]));
    }
    if (ready > 0) {
        for (let k in 0..2) {
            // Ce qui reste d'une liste est dans le même ordre qu'avant.
            let list = lists + k * size;
            var next = 0;
            for (let i in 0..<count) {
                if (next == peek4(list)) { break; }
                if (peek4(at + i * 8) != peek(list + 8 + next * 8)) { continue; }
                poke2(at + i * 8 + 6, 1);
                next++;
            }
        }
    }
    give(lists, size * 3);
    return ready;
}
private method addToList(list: int, file: int) {
    poke(list + 8 + peek(list) * 8, file);
    poke(list, peek(list) + 1);
}

// La taille d'un fichier que l'on peut envoyer ; -1 s'il est introuvable, ou si c'est un dossier.
private method(int) readableSize(path: int) {
    let file = openToRead(path);
    if (file < 0) { return -1; }
    let size = regularSize(file);
    closeFile(file);
    return size;
}
