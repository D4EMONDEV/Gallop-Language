// --- Le réseau ------------------------------------------------------------------------------------------------
// Les fichiers de ce dossier ne s'ajoutent au moteur que si le programme se sert du réseau. runtime/network.gp annonce leurs méthodes sous un
// autre nom : gp_net_connect y est netConnect. Ce qui change d'un système à l'autre est dans linux et dans windows.

// Une socket du système. Plusieurs tâches peuvent s'en servir, chacune par sa propre GpSocket.
private let HOLDERS = 0;                    // les GpSocket qui la désignent
private let FILE = 8;                       // son numéro, ou -1 ; lire et écrire n'attendent jamais d'eux-mêmes : voir netWait
private let TLS = 16;                       // de quoi la rendre secrète, pour https : voir secure.gp
private let HAS_ENDED = 24;                 // l'autre n'enverra plus rien
private let HAS_V6 = 32;
private let ARRIVED = 40;                   // les octets reçus, leur nombre, puis la place prise
private let READ_AT = 64;                   // et déjà lus jusque-là
private let USERS = 72;                     // ceux qui s'en servent en ce moment : elle ne se ferme vraiment qu'après eux
private let IS_SHUT = 80;                   // on a demandé de la fermer
private let IS_READING = 88;                // une seule tâche à la fois lit, et une seule écrit
private let IS_WRITING = 96;
private let IS_TAKING = 104;                // un verrou : prendre ce qui est arrivé et fermer ne se font jamais en même temps
private let WIRE_SIZE = 112;

// Une GpSocket commence par l'adresse de cette socket.
private let IS_OVER = 8;                    // fermée par elle, et non par celle d'une autre tâche
private let LIMIT = 16;                     // attente la plus longue, en secondes ; 0 : sans limite
private let BODY = 24;                      // le corps d'un message : ses octets, leur nombre, puis la place prise
private let OWN_PORT = 48;                  // le sien si elle attend des connexions ou des messages
private let PEER = 56;                      // l'adresse de l'autre : un texte, ou 0
private let PEER_PORT = 64;
private let PROBLEM = 72;                   // la raison du dernier échec : un texte, ou 0
private let SOCKET_SIZE = 80;

private let CAN_READ = 1;                   // ce que l'on attend d'une socket
private let CAN_WRITE = 4;
// Les erreurs portent partout les numéros de Linux, avec un signe moins.
private let NOT_NOW = -11;                  // il faudrait attendre
private let INTERRUPTED = -4;
private let STARTED = -115;                 // la connexion est en cours
private let AGAIN = -1;                     // ce que répondent readTls et writeTls quand il faut recommencer
private let BROKEN = -2;
private let CLOSED = "cette connexion est fermée";
private let CUT = "la connexion a été coupée avant la fin";
private let UNREADABLE = "réponse incompréhensible";

private method(int) netNew(limit: double) {
    let w = newBlock(WIRE_SIZE);
    poke(w + HOLDERS, 1);
    poke(w + FILE, -1);
    let s = newBlock(SOCKET_SIZE);
    poke(s, w);
    poke(s + LIMIT, bitsOf(limit));
    return s;
}

private method(bool) netFail(s: int, why: string) {
    netForgive(s);
    poke(s + PROBLEM, again(addressOf(if (netIsClosed(s)) CLOSED else why)));       // si une autre tâche l'a fermée, tout le reste en vient
    return false;
}
private method netForgive(s: int) {
    release(peek(s + PROBLEM));
    poke(s + PROBLEM, 0);
}
private method(bool) hasFailed(s: int) { return peek(s + PROBLEM) != 0; }

// La raison du dernier échec, une seule fois ; 0 s'il n'y en a pas.
private method(int) netError(s: int) {
    let why = peek(s + PROBLEM);
    poke(s + PROBLEM, 0);
    return why;
}

// Ce que veut dire ce numéro d'erreur.
private method(string) reasonOf(error: int) {
    return match (error) {
        1, 13 => "accès refusé";
        2 => "ce chemin n'existe pas";
        4 => "attente interrompue";
        12 => "mémoire insuffisante";
        20 => "un morceau de ce chemin n'est pas un dossier";
        21 => "c'est un dossier";
        16, 26 => "un autre programme s'en sert";
        22 => "${SYSTEM} refuse cette adresse ou ce chemin";
        23, 24 => "trop de fichiers ou de connexions ouverts";
        28 => "le disque est plein";
        30 => "ce disque ne peut pas être modifié";
        32, 104 => "l'autre a fermé la connexion";
        97 => "cet ordinateur ne connaît pas ce genre d'adresse";
        100, 101, 113 => "hors d'atteinte, peut-être faute de réseau";
        110 => "délai dépassé";
        111 => "connexion refusée";
        else => "erreur ${error} de ${SYSTEM}";
    };
}

// --- Des octets qui s'allongent ---
// Leur adresse, leur nombre, puis la place prise.

// De la place pour `count` octets de plus.
private method(int) roomAfter(b: int, count: int) {
    let used = peek(b + 8);
    let old = peek(b + 16);
    if (old - used < count) {
        let wanted = max(2 * old, used + count + 256);
        poke(b, if (old == 0) take(wanted) else widen(peek(b), old, used, wanted));
        poke(b + 16, wanted);
    }
    return peek(b) + used;
}
private method addOctets(b: int, from: int, count: int) {
    copyWords(roomAfter(b, count), from, count);
    poke(b + 8, peek(b + 8) + count);
}
private method dropOctets(b: int) {
    if (peek(b + 16) > 0) { give(peek(b), peek(b + 16)); }
    fillBytes(b, 0, 24);
}

// Où se trouve cet octet ; -1 s'il n'y est pas.
private method(int) placeOfOctet(from: int, count: int, wanted: int) {
    let all = wanted * ONES;
    var i = 0;
    while (i < count) {
        while (count - i >= 8) {                // huit octets à la fois, tant qu'il n'y est pas
            let block = peek(from + i) ^ all;
            if ((block - ONES) & ~block & 0x80 * ONES != 0) { break; }
            i += 8;
        }
        if (i < count && peek1(from + i) == wanted) { return i; }
        i++;
    }
    return -1;
}

// Des octets reçus, comme texte. Un octet nul, que personne ne verrait, devient U+FFFD comme tout ce qui n'est pas de l'UTF-8.
private method(int) receivedText(from: int, count: int) {
    var zero = placeOfOctet(from, count, 0);
    if (zero < 0) { return textFromBytes(from, count); }
    let start = Engine.textTop;
    var at = 0;
    while (zero >= 0) {
        addBytes(from + at, zero);
        addChar(0xFFFD);
        at += zero + 1;
        zero = placeOfOctet(from + at, count - at, 0);
    }
    addBytes(from + at, count - at);
    let text = textFromBytes(Engine.text + start, Engine.textTop - start);
    Engine.textTop = start;
    return text;
}

// --- Attendre ---

// Attend que l'une de ces sockets soit prête. `at` les décrit comme le veut Linux, sur 8 octets chacune : son numéro, ce que l'on en attend sur
// 2 octets, puis ce qui est arrivé sur 2 autres. La place suivante est libre : l'arrêt de cette tâche y sonnera. `limit` en secondes ; négatif : sans limite. Renvoie combien sont prêts, ou une erreur.
private method(int) pollFiles(at: int, count: int, limit: double) {
    let end = seconds() + limit;
    flushOutput();                          // ce qui est déjà affiché doit se voir pendant l'attente
    let alarm = pauseTask();
    if (alarm == -2) { return INTERRUPTED; }
    poke4(at + count * 8, alarm);
    poke4(at + count * 8 + 4, CAN_READ);
    var ready = INTERRUPTED;
    while (ready == INTERRUPTED) {
        ready = pollOnce(at, count + 1, if (limit < 0.0) -1.0 else max(min(end - seconds(), 1e6), 0.0));
    }
    if (ready > 0 && peek2(at + count * 8 + 6) != 0) { ready = INTERRUPTED; }
    resumeTask();
    return ready;
}

private method(int) waitFile(file: int, events: int, limit: double) {
    let at = newBlock(16);
    poke4(at, file);
    poke4(at + 4, events);
    let ready = pollFiles(at, 1, limit);
    give(at, 16);
    return ready;
}

private method(bool) netIsClosed(s: int) { return peek(peek(s) + IS_SHUT) != 0; }

private method(bool) netWait(s: int, events: int) {
    let limit = realOf(peek(s + LIMIT));
    let end = seconds() + limit;
    var ready = 0;
    while (ready == 0 && !netIsClosed(s)) {
        let left = if (limit > 0.0) max(end - seconds(), 0.0) else 1e6;
        let isBlind = CLOSES_IN_SILENCE && hasTasks();      // une autre tâche l'a peut-être fermée : il faut regarder de temps en temps
        ready = waitFile(peek(peek(s) + FILE), events, if (isBlind) min(left, 0.1) else left);
        if (limit > 0.0 && seconds() >= end) { break; }
    }
    if (netIsClosed(s)) { return netFail(s, CLOSED); }      // par une autre tâche, pendant l'attente
    if (ready > 0) { return true; }
    return netFail(s, if (ready == 0) "délai dépassé" else reasonOf(-ready));
}

// Attend que l'une de ces sockets ait quelque chose à lire ; les autres deviennent -1.
private method netWaitAny(list: int, count: int, limit: double) {
    let at = take((count + 1) * 8);
    let files = peek(list + 32);
    for (let i in 0..<count) {
        poke4(at + i * 8, peek(files + i * 8));
        poke4(at + i * 8 + 4, CAN_READ);
    }
    let ready = pollFiles(at, count, limit);
    for (let i in 0..<count) { if (ready <= 0 || peek2(at + i * 8 + 6) == 0) { poke(files + i * 8, -1); } }
    give(at, (count + 1) * 8);
}

// --- Partager une socket ---

private method lockWires() { if (hasTasks()) { lock(TASKS); } }
private method unlockWires() { if (hasTasks()) { unlock(TASKS); } }

private method netShut(s: int) {            // plus personne ne s'en sert
    let w = peek(s);
    if (peek(w + TLS) != 0) { endTls(s); }
    if (peek(w + FILE) >= 0) { closeSocket(peek(w + FILE)); }
    poke(w + FILE, -1);
}

private method netClose(s: int) {
    let w = peek(s);
    poke(s + IS_OVER, 1);
    lockWires();
    let isFirst = peek(w + IS_SHUT) == 0;   // une autre tâche la ferme peut-être déjà
    let isFree = isFirst && peek(w + USERS) == 0;
    poke(w + IS_SHUT, 1);
    if (isFirst && !isFree) {
        lockAt(w + IS_TAKING);
        shutSocket(peek(w + FILE), 2);      // réveille les tâches qui s'en servent
        unlockAt(w + IS_TAKING);
    }
    unlockWires();
    if (isFree) { netShut(s); }
}

private method netFree(s: int) {
    let w = peek(s);
    lockWires();
    let left = peek(w + HOLDERS) - 1;
    poke(w + HOLDERS, left);
    unlockWires();
    if (left == 0) {
        netShut(s);
        dropOctets(w + ARRIVED);
        give(w, WIRE_SIZE);
    }
    dropOctets(s + BODY);
    release(peek(s + PEER));
    release(peek(s + PROBLEM));
    give(s, SOCKET_SIZE);
}

// Pour une autre tâche : la même socket, avec son propre délai et ses propres erreurs.
private method(int) holdSocket(s: int) {
    if (s == 0) { return 0; }
    let other = take(SOCKET_SIZE);
    copyWords(other, s, SOCKET_SIZE);
    fillBytes(other + BODY, 0, 24);
    let peer = peek(s + PEER);
    if (peer != 0) { poke(other + PEER, textOf(peer + TEXT, textSize(peer))); }
    poke(other + PROBLEM, 0);
    lockWires();
    poke(peek(s), peek(peek(s)) + 1);
    unlockWires();
    return other;
}

// Avant de se servir d'une socket ouverte ; netLeave doit suivre. `turn` : une seule tâche à la fois fait cela, IS_READING ou IS_WRITING, ou 0.
// Faux si elle est fermée, ou si l'on arrête cette tâche.
private method(bool) netEnter(s: int, turn: int) {
    let w = peek(s);
    while (true) {
        lockWires();
        let isOpen = peek(w + IS_SHUT) == 0 && peek(w + FILE) >= 0;
        let isMine = isOpen && (turn == 0 || peek(w + turn) == 0);
        if (isMine) {
            poke(w + USERS, peek(w + USERS) + 1);
            if (turn != 0) { poke(w + turn, 1); }
        }
        unlockWires();
        if (isMine) { return true; }
        if (!isOpen) { return netFail(s, CLOSED); }
        if (waitFile(-1, 0, 0.01) < 0) { return netFail(s, reasonOf(4)); }
    }
}

private method netLeave(s: int, turn: int) {
    let w = peek(s);
    lockWires();
    if (turn != 0) { poke(w + turn, 0); }
    let left = peek(w + USERS) - 1;
    poke(w + USERS, left);
    let isLast = left == 0 && peek(w + IS_SHUT) != 0;
    unlockWires();
    if (isLast) { netShut(s); }
}

// De même pour lire. Si une autre tâche a fermé la connexion, il n'y a simplement plus rien à lire.
private method(bool) netEnterRead(s: int) {
    if (netEnter(s, IS_READING)) { return true; }
    forgiveClosed(s);
    return false;
}
private method netLeaveRead(s: int) {
    forgiveClosed(s);
    netLeave(s, IS_READING);
}
private method forgiveClosed(s: int) { if (netIsClosed(s) && peek(s + IS_OVER) == 0) { netForgive(s); } }

private method netTimeout(s: int, limit: double) { poke(s + LIMIT, bitsOf(limit)); }
private method(int) netFd(s: int) { return peek(peek(s) + FILE); }
private method(int) netPort(s: int) { return peek(s + OWN_PORT); }
private method(int) netPeer(s: int) { return if (peek(s + PEER) == 0) textOf(0, 0) else again(peek(s + PEER)); }
private method(int) netPeerPort(s: int) { return peek(s + PEER_PORT); }

// --- Ouvrir ---

// Retient de qui il s'agit.
private method namePeer(s: int, at: int) {
    release(peek(s + PEER));
    poke(s + PEER, again(addressOf(showPlace(placeAt(at)))));
    poke(s + PEER_PORT, portAt(at));
}

private method(int) netConnect(host: int, port: int, limit: double) {
    let s = netNew(limit);
    let w = peek(s);
    let name = sharedText(host);
    let at = take(32);
    var why = 0;
    for (let p in findPlaces(s, name, port, 0)) {
        let file = openSocket(p.isV6, false);
        why = -min(file, 0);
        if (why != 0) { continue; }
        poke(w + FILE, file);
        let error = connectSocket(file, at, writePlace(at, p, port));
        why = if (error != STARTED) -error else if (netWait(s, CAN_WRITE)) problemOf(file) else 110;
        if (why == 0) {
            sendAtOnce(file);
            if (findPeer(file, at)) { namePeer(s, at); }
            break;
        }
        netForgive(s);
        closeSocket(file);
        poke(w + FILE, -1);
    }
    give(at, 32);
    if (peek(w + FILE) < 0 && !hasFailed(s)) { netFail(s, "${reasonOf(why)} : ${name}:${port}"); }
    return s;
}

// Attend des connexions, ou des messages UDP. `host` vide : par toutes les adresses de cet ordinateur.
private method(int) netListen(host: int, port: int, isUdp: bool) {
    let s = netNew(0.0);
    let w = peek(s);
    let name = sharedText(host);
    let at = take(32);
    var why = 0;
    // Une socket IPv6 reçoit aussi l'IPv4 ; pour « localhost », l'IPv4 d'abord. Un port déjà pris l'est pour les deux, même si Windows veut bien.
    for (let isV6 in if (name == "") [true, false] else [false, true]) {
        if (peek(w + FILE) >= 0 || why is 98 or 13) { break; }
        netForgive(s);
        let places = if (name == "") [anyPlace(isV6)] else findPlaces(s, name, port, if (isV6) 6 else 4);
        if (places.length == 0 || hasFailed(s)) { continue; }
        let file = openSocket(isV6, isUdp);
        if (file < 0) { why = -file; continue; }
        prepareListener(file, isV6, isUdp);
        let error = startListening(file, at, writePlace(at, places[0], port), isUdp);
        if (error != 0) {
            why = -error;
            closeSocket(file);
            continue;
        }
        poke(w + FILE, file);
        poke(w + HAS_V6, if (isV6) 1 else 0);
        if (findOwn(file, at)) { poke(s + OWN_PORT, portAt(at)); }
    }
    give(at, 32);
    if (peek(w + FILE) >= 0 || why == 0) { return s; }
    netFail(s, match (why) {
        98 => "le port ${port} est déjà utilisé";
        13 => "le port ${port} est ${PORT_KEEPER}";
        99 => "cet ordinateur n'a pas l'adresse ${name}";
        else => "impossible d'attendre sur le port ${port} : ${reasonOf(why)}";
    });
    return s;
}

private method(int) netAccept(server: int) {
    let s = netNew(0.0);
    let at = take(32);
    var isGood = netEnter(server, 0);
    while (isGood) {
        let file = acceptSocket(peek(peek(server) + FILE), at);
        if (file >= 0) {
            netLeave(server, 0);
            poke(peek(s) + FILE, file);
            sendAtOnce(file);
            namePeer(s, at);
            break;
        }
        if (file is INTERRUPTED or -103) { continue; }      // celui-ci est déjà reparti
        isGood = if (file == NOT_NOW) netWait(server, CAN_READ) else netFail(server, "connexion impossible : ${reasonOf(-file)}");
        if (!isGood) { netLeave(server, 0); }
    }
    give(at, 32);
    if (isGood) { return s; }
    if (netIsClosed(server)) { netFail(s, "ce serveur est fermé"); netForgive(server); } else { poke(s + PROBLEM, netError(server)); }
    return s;
}

// --- Recevoir ---

private method(int) unread(w: int) { return peek(w + ARRIVED + 8) - peek(w + READ_AT); }
private method(int) unreadAt(w: int) { return peek(w + ARRIVED) + peek(w + READ_AT); }
private method skipRead(w: int, count: int) { poke(w + READ_AT, peek(w + READ_AT) + count); }

// Prend ce qui est arrivé, sauf si une autre tâche vient de fermer la connexion : ce qui reste non lu apprend aussitôt à l'autre que plus personne ne
// l'écoute. S'il était lu après la fermeture, Linux ne lui dirait pas que la place est libre, et il attendrait des minutes pour continuer.
private method(int) takePart(s: int, to: int, size: int) {
    let w = peek(s);
    if (!hasTasks()) { return receivePart(peek(w + FILE), to, size, 0); }
    lockAt(w + IS_TAKING);
    let count = if (netIsClosed(s)) 0 else receivePart(peek(w + FILE), to, size, 0);
    unlockAt(w + IS_TAKING);
    return count;
}

// Ajoute ce qui arrive à ce qui est déjà là. Faux si l'autre a fini, ou en cas d'échec. `waits` : attend qu'il arrive quelque chose.
private method(bool) netFill(s: int, waits: bool) {
    let w = peek(s);
    if (peek(w + HAS_ENDED) != 0) { return false; }
    if (peek(w + READ_AT) > 0) {            // ce qui est déjà lu laisse sa place
        let left = unread(w);
        copyBytes(peek(w + ARRIVED), unreadAt(w), left);
        poke(w + ARRIVED + 8, left);
        poke(w + READ_AT, 0);
    }
    while (true) {
        let to = roomAfter(w + ARRIVED, 16384);
        var count = 0;
        if (peek(w + TLS) != 0) {
            count = readTls(s, to, 16384);
            if (count == AGAIN) { continue; }
            if (count == BROKEN) { return false; }
        } else {
            count = takePart(s, to, 16384);
            if (count == INTERRUPTED) { continue; }
            if (count == NOT_NOW) {
                if (!waits) { return true; }
                if (!netWait(s, CAN_READ)) { return false; }
                continue;
            }
        }
        if (netIsClosed(s)) { return netFail(s, CLOSED); }      // par une autre tâche : le début d'une ligne n'en est pas une
        if (count <= 0) {                   // fermée, proprement ou non
            poke(w + HAS_ENDED, 1);
            return false;
        }
        poke(w + ARRIVED + 8, peek(w + ARRIVED + 8) + count);
        return true;
    }
}

// La prochaine ligne, sans sa fin ; 0 s'il n'y en a plus. `limit` : sa plus grande longueur, ou 0.
private method(int) lineNow(s: int, limit: int) {
    let w = peek(s);
    var seen = 0;
    while (true) {
        let left = unread(w);
        let end = placeOfOctet(unreadAt(w) + seen, left - seen, 10);
        let count = if (end < 0) left else seen + end;
        if (limit > 0 && count > limit) { netFail(s, "ligne trop longue"); return 0; }
        if (end < 0) {
            seen = left;
            if (netFill(s, true)) { continue; }
            if (left == 0 || hasFailed(s)) { return 0; }
        }
        let from = unreadAt(w);
        skipRead(w, if (end < 0) count else count + 1);
        return receivedText(from, if (count > 0 && peek1(from + count - 1) == 13) count - 1 else count);
    }
}
private method(int) netReadLine(s: int, limit: int) {
    if (!netEnterRead(s)) { return 0; }
    let line = lineNow(s, limit);
    netLeaveRead(s);
    return line;
}

// Exactement `size` octets ; 0 si l'autre s'arrête avant.
private method(int) netRead(s: int, size: int) {
    if (!netEnterRead(s)) { return 0; }
    let w = peek(s);
    let wanted = max(size, 0);
    var isThere = true;
    while (isThere && unread(w) < wanted) { isThere = netFill(s, true); }
    var text = 0;
    if (isThere) {
        text = receivedText(unreadAt(w), wanted);
        skipRead(w, wanted);
    }
    netLeaveRead(s);
    return text;
}

// Tout ce que l'autre envoie, jusqu'à ce qu'il ferme la connexion.
private method(int) netReadAll(s: int) {
    if (!netEnterRead(s)) { return 0; }
    let w = peek(s);
    while (netFill(s, true)) { }
    var text = 0;
    if (!hasFailed(s)) {
        text = receivedText(unreadAt(w), unread(w));
        skipRead(w, unread(w));
    }
    netLeaveRead(s);
    return text;
}

// Y a-t-il une ligne vide parmi ces octets ? Elle termine l'en-tête d'une demande.
private method(bool) hasBlankLine(from: int, count: int) {
    var at = 0;
    while (true) {
        let next = placeOfOctet(from + at, count - at, 10);
        if (next < 0) { return false; }
        at += next + 1;
        if (at < count && peek1(from + at) == 10) { return true; }
        if (at > 1 && at + 1 < count && peek1(from + at - 2) == 13 && peek1(from + at) == 13 && peek1(from + at + 1) == 10) { return true; }
    }
}

// Où en est une demande reçue par un serveur web, sans jamais attendre : 0, elle n'est pas encore complète ; 1, son en-tête est là ; 2, il est trop
// long ; -1, l'autre est parti.
private method(int) netPull(s: int) {
    if (!netEnterRead(s)) { return -1; }
    let w = peek(s);
    let isOpen = netFill(s, false);
    let left = unread(w);
    var state = if (left > 65536) 2 else 0;
    if (!isOpen) { state = -1; }
    if (left > 0 && hasBlankLine(unreadAt(w), left)) { state = 1; } else { netForgive(s); }
    netLeaveRead(s);
    return state;
}

// --- Le corps d'un message HTTP ---

// Où il va : dans ce fichier, ou dans la GpSocket si c'est -1. `limit` : 0 s'il n'y en a pas.
private class Sink {
    let file: int;
    let limit: int;
    var done: int = 0;
}

private method(bool) takeBody(s: int, to: Sink, size: int) {       // -1 : jusqu'à la fermeture
    let w = peek(s);
    var left = size;
    while (left != 0) {
        var count = unread(w);
        if (count == 0) {
            if (netFill(s, true)) { continue; }
            if (hasFailed(s)) { return false; }
            return size < 0 || netFail(s, CUT);
        }
        if (left > 0) { count = min(count, left); }
        to.done += count;
        if (to.limit > 0 && to.done > to.limit) { return netFail(s, "texte trop long"); }
        if (to.file < 0) { addOctets(s + BODY, unreadAt(w), count); }
        else if (!writeBytesTo(to.file, unreadAt(w), count)) { return netFail(s, "écriture impossible : le disque est peut-être plein"); }
        skipRead(w, count);
        if (left > 0) { left -= count; }
    }
    return true;
}

private method(string?) lineText(s: int, limit: int) {
    let line = lineNow(s, limit);
    return if (line == 0) null else textAt(line);
}
private method(bool) refuseLine(s: int, line: string?) { return !hasFailed(s) && netFail(s, if (line == null) CUT else UNREADABLE); }

// Le corps arrive par morceaux, chacun précédé de sa taille.
private method(bool) takePieces(s: int, to: Sink) {
    while (true) {
        let line = lineText(s, 1000);
        let size = if (line == null) null else wholeNumber(line.split(';')[0].split(' ')[0], 16, 15);
        if (size == null) { return refuseLine(s, line); }
        if (size == 0) { break; }
        if (!takeBody(s, to, size)) { return false; }
        let end = lineText(s, 10);
        if (end != "") { return refuseLine(s, end); }
    }
    while ((lineText(s, 65536) ?? "") != "") { }        // quelques en-têtes suivent parfois le dernier
    return !hasFailed(s);
}

// Un nombre écrit seulement avec des chiffres, `most` au plus sans compter les zéros du début.
private method(int?) wholeNumber(text: string, base: int, most: int) {
    var isFirst = true;
    var digits = "";
    for (let c in text) {
        if (!(c >= '0' && c <= '9' || base == 16 && (c >= 'a' && c <= 'f' || c >= 'A' && c <= 'F'))) { return null; }
        if (isFirst && c == '0') { continue; }
        isFirst = false;
        digits += c;
    }
    if (text == "" || digits.length > most) { return null; }
    return if (digits == "") 0 else digits.toInt(base);
}

// `size` octets, -1 : jusqu'à la fermeture, ou -2 : par morceaux. `path` : le fichier où les ranger.
private method(bool) netReadBody(s: int, size: int, path: int, limit: int) {
    if (!netEnterRead(s)) { return false; }
    dropOctets(s + BODY);
    var file = -1;
    var isGood = true;
    if (path != 0) {
        file = openToWrite(path, false);
        if (file < 0) { isGood = netFail(s, "impossible d'écrire « ${sharedText(path)} » : ${reasonOf(-file)}"); }
    }
    if (isGood) {
        let to = Sink { file: file, limit: limit };
        isGood = if (size == -2) takePieces(s, to) else takeBody(s, to, size);
        if (file >= 0 && !closeFile(file) && isGood) { isGood = netFail(s, "écriture impossible : le disque est peut-être plein"); }
    }
    netLeaveRead(s);
    return isGood;
}

// La taille du corps gardé par netReadBody, si netBody doit y changer quelque chose pour en faire un texte ; sinon 0.
private method(int) netBodySize(s: int, isLatin: bool) {
    let from = peek(s + BODY);
    let size = peek(s + BODY + 8);
    var i = 0;
    while (i < size) {
        let count = checkChar(from + i, size - i);
        if (count == 0 || peek1(from + i) == 0 || isLatin && count > 1) { return size; }
        i += count;
    }
    return 0;
}
private method netBodyBytes(s: int, list: int) {
    for (let i in 0..<peek(s + BODY + 8)) { poke(peek(list + 32) + i * 8, peek1(peek(s + BODY) + i)); }
}

// Le corps gardé par netReadBody. `isLatin` : il est en ISO-8859-1, comme sur certains vieux sites.
private method(int) netBody(s: int, isLatin: bool) {
    let from = peek(s + BODY);
    let size = peek(s + BODY + 8);
    var text = 0;
    if (isLatin) {
        let start = Engine.textTop;
        for (let i in 0..<size) { if (peek1(from + i) != 0) { addChar(peek1(from + i)); } }
        text = endText(start);
    } else { text = receivedText(from, size); }
    dropOctets(s + BODY);
    return text;
}

// --- Envoyer ---

private method(bool) netSend(s: int, from: int, count: int) {
    let w = peek(s);
    var at = from;
    var left = count;
    while (left > 0) {
        var sent = 0;
        if (peek(w + TLS) != 0) {
            sent = writeTls(s, at, min(left, 16384));
            if (sent == AGAIN) { continue; }
            if (sent == BROKEN) { return false; }
        } else {
            sent = sendPart(peek(w + FILE), at, left, 0, 0);
            if (sent == INTERRUPTED) { continue; }
            if (sent == NOT_NOW) {
                if (!netWait(s, CAN_WRITE)) { return false; }
                continue;
            }
            if (sent < 0) { return netFail(s, if (sent is -32 or -104) reasonOf(32) else "envoi impossible : ${reasonOf(-sent)}"); }
        }
        at += sent;
        left -= sent;
    }
    return true;
}

private method(bool) netWrite(s: int, text: int) {
    if (!netEnter(s, IS_WRITING)) { return false; }
    let isGood = netSend(s, text + TEXT, textSize(text));
    netLeave(s, IS_WRITING);
    return isGood;
}

// Les octets d'un int[].
private method(bool) netWriteBytes(s: int, list: int) {
    if (!netEnter(s, IS_WRITING)) { return false; }
    let count = peek(list + 16);
    let part = take(65536);
    var isGood = true;
    for (var from = 0; isGood && from < count; from += 65536) {
        let size = min(count - from, 65536);
        for (let i in 0..<size) {
            let b = peek(peek(list + 32) + (from + i) * 8);
            if (b < 0 || b > 255) { isGood = netFail(s, "un octet va de 0 à 255, et non ${b}"); break; }
            poke1(part + i, b);
        }
        isGood = isGood && netSend(s, part, size);
    }
    give(part, 65536);
    netLeave(s, IS_WRITING);
    return isGood;
}

private method(int) netSize(text: int) { return textSize(text); }

// La taille d'un fichier que l'on peut envoyer ; -1 s'il est introuvable, ou si c'est un dossier.
private method(int) netFileSize(path: int) { return readableSize(path); }

// Exactement `size` octets, même si le fichier change entre-temps.
private method(bool) netSendFile(s: int, path: int, size: int) {
    if (!netEnter(s, IS_WRITING)) { return false; }
    let file = openToRead(path);
    let part = take(65536);
    var isGood = file >= 0 || netFail(s, "impossible de lire « ${sharedText(path)} »");
    var left = size;
    while (isGood && left > 0) {
        let count = readPart(file, part, min(left, 65536));
        isGood = if (count > 0) netSend(s, part, count) else netFail(s, "« ${sharedText(path)} » a changé pendant son envoi");
        left -= count;
    }
    give(part, 65536);
    if (file >= 0) { closeFile(file); }
    netLeave(s, IS_WRITING);
    return isGood;
}

// Ferme une connexion dont on n'a pas lu toute la demande. Sans attendre un peu, la réponse serait perdue avec le reste.
private method netFinish(s: int) {
    if (!netEnterRead(s)) { return; }
    let w = peek(s);
    shutSocket(peek(w + FILE), 1);
    let end = seconds() + 1.0;
    netTimeout(s, 0.3);
    var isOpen = true;
    while (isOpen && seconds() < end) {
        skipRead(w, unread(w));
        isOpen = netFill(s, true);
    }
    netLeaveRead(s);
    netForgive(s);
    netClose(s);
}

// --- UDP ---

private method(bool) netSendTo(s: int, host: int, port: int, text: int) {
    if (!netEnter(s, 0)) { return false; }
    let w = peek(s);
    let name = sharedText(host);
    let isV6 = peek(w + HAS_V6) != 0;
    let places = findPlaces(s, name, port, if (isV6) 0 else 4);
    let to = places.find(p => !p.isV6) ?? (if (places.length > 0) places[0] else null);       // l'IPv4 d'abord : bien des programmes n'écoutent qu'elle
    var isGood = to != null;
    if (to != null) {
        let at = take(32);
        let size = writePlace(at, if (isV6) to.inV6() else to, port);
        while (isGood) {
            let sent = sendPart(peek(w + FILE), text + TEXT, textSize(text), at, size);
            if (sent >= 0) { break; }
            if (sent == INTERRUPTED) { continue; }
            isGood = if (sent == NOT_NOW) netWait(s, CAN_WRITE)
                else netFail(s, if (sent == -90) "message trop long pour l'UDP : ${textSize(text)} octets, sur 65507 au plus"
                    else "envoi impossible à ${name}:${port} : ${reasonOf(-sent)}");
        }
        give(at, 32);
    }
    netLeave(s, 0);
    return isGood;
}

// Le prochain message ; netPeer et netPeerPort disent ensuite d'où il vient.
private method(int) netReceive(s: int) {
    if (!netEnter(s, 0)) { return 0; }
    let part = take(65536);
    let at = take(32);
    var text = 0;
    while (text == 0) {
        let count = receivePart(peek(peek(s) + FILE), part, 65536, at);
        if (netIsClosed(s)) { netFail(s, CLOSED); break; }  // ce n'est pas un message vide
        if (count >= 0) {
            namePeer(s, at);
            text = receivedText(part, count);
        }
        else if (count == INTERRUPTED) { continue; }
        else if (count != NOT_NOW) { netFail(s, "réception impossible : ${reasonOf(-count)}"); break; }
        else if (!netWait(s, CAN_READ)) { break; }
    }
    give(at, 32);
    give(part, 65536);
    netLeave(s, 0);
    return text;
}

// --- Adresses des pages ---

private method(bool) isLetterOrDigit(c: int) { return c >= 48 && c <= 57 || c >= 65 && c <= 90 || c >= 97 && c <= 122; }
private method(int) hexDigit(c: int) {      // -1 si ce n'en est pas un
    return if (c >= 48 && c <= 57) c - 48 else if (c >= 65 && c <= 70) c - 55 else if (c >= 97 && c <= 102) c - 87 else -1;
}

// é -> %C3%A9. `keep` : les signes à laisser tels quels, en plus des lettres et des chiffres.
private method(int) netEncode(text: int, keep: int) {
    let start = Engine.textTop;
    for (let i in 0..<textSize(text)) {
        let c = peek1(text + TEXT + i);
        if (isLetterOrDigit(c) || c < 128 && placeOfOctet(keep + TEXT, textSize(keep), c) >= 0) { addChar(c); continue; }
        addChar(37);
        for (let digit in [c >> 4, c & 15]) { addChar(if (digit < 10) 48 + digit else 55 + digit); }
    }
    return endText(start);
}

// %C3%A9 -> é. `isForm` : un « + » est une espace, comme dans ce qui suit le « ? » d'une adresse.
private method(int) netDecode(text: int, isForm: bool) {
    let start = Engine.textTop;
    let size = textSize(text);
    var i = 0;
    while (i < size) {
        var c = peek1(text + TEXT + i);
        i++;
        if (c == 43 && isForm) { c = 32; }
        else if (c == 37 && i + 1 < size && hexDigit(peek1(text + TEXT + i)) >= 0 && hexDigit(peek1(text + TEXT + 1 + i)) >= 0) {
            c = hexDigit(peek1(text + TEXT + i)) << 4 | hexDigit(peek1(text + TEXT + 1 + i));
            i += 2;
        }
        poke1(openText(1), c);
        Engine.textTop++;
    }
    let result = receivedText(Engine.text + start, Engine.textTop - start);
    Engine.textTop = start;
    return result;
}
