// --- Trouver l'adresse d'un nom, sous Linux --------------------------------------------------------------------
// Dans /etc/hosts, puis auprès des serveurs de noms que donne /etc/resolv.conf, ou des appareils du réseau local si le nom finit par « .local ».

private method(string) zoneName(zone: int) {
    for (let name in listFolder("/sys/class/net") ?? []) { if (zoneOf(name) == zone) { return name; } }
    return "${zone}";
}
private method(int?) zoneOf(name: string) {
    if (name == "" || name.contains("/")) { return null; }
    return wholeNumber(name, 10, 9) ?? wholeNumber((readFile("/sys/class/net/${name}/ifindex") ?? "").trim(), 10, 9);
}

private method(string[]) wordsOf(line: string) { return line.split('#')[0].replace("\t", " ").split(' ').filter(w => w != ""); }

// Ce que cet ordinateur sait sans rien demander.
private method(Place[]) knownPlaces(name: string) {
    let found: Place[] = [];
    for (let line in readLines("/etc/hosts") ?? []) {
        let words = wordsOf(line);
        if (words.length < 2 || !words.slice(1).any(w => w.toLower() == name)) { continue; }
        if (let p = parsePlace(words[0])) { if (!found.contains(p)) { found.push(p); } }
    }
    if (found.length > 0) { return found; }
    let here = Place { isV6: false, bytes: [127, 0, 0, 1] };
    if (name == "localhost" || name.endsWith(".localhost")) { return [here, parsePlace("::1")!]; }
    let own = (readFile("/proc/sys/kernel/hostname") ?? "").trim().toLower();
    return if (name == own) [here] else [];
}

// --- Demander à un serveur de noms ---

private struct NameServer {
    place: Place;
    port: int = 53;                         // un autre peut suivre son adresse : 127.0.0.1:5353
}
private struct Book {
    servers: NameServer[];
    ends: string[];                         // ce que l'on peut ajouter à un nom court
    dots: int;                              // un nom qui a autant de points se cherche d'abord tel quel
    turns: int;
    patience: double;                       // en secondes
}

private method(Book) readBook() {
    var servers: NameServer[] = [];
    var ends: string[] = [];
    var dots = 1;
    var turns = 2;
    var patience = 5.0;
    for (let line in readLines("/etc/resolv.conf") ?? []) {
        let words = wordsOf(line.replace(";", "#"));
        if (words.length < 2) { continue; }
        match (words[0]) {
            "nameserver" => {
                let parts = words[1].split(':');
                let port = if (parts.length == 2) wholeNumber(parts[1], 10, 5) ?? 0 else 53;
                let place = parsePlace(if (parts.length == 2) parts[0] else words[1]);
                if (place != null && servers.length < 3) { servers.push(NameServer { place: place, port: port }); }
            }
            "search", "domain" => ends = words.slice(1).filter(w => w != ".");
            "options" => for (let word in words) {
                let parts = word.split(':');
                let n = if (parts.length == 2) wholeNumber(parts[1], 10, 3) else null;
                if (n == null) { continue; }
                match (parts[0]) {
                    "ndots" => dots = min(n, 15);
                    "attempts" => turns = max(min(n, 5), 1);
                    "timeout" => patience = double(max(min(n, 30), 1));
                    else => {}
                }
            }
            else => {}
        }
    }
    if (servers.length == 0) { servers = [NameServer { place: Place { isV6: false, bytes: [127, 0, 0, 1] } }]; }
    return Book { servers: servers, ends: ends, dots: dots, turns: turns, patience: patience };
}

// Les adresses de ce nom : aucune s'il n'existe pas, null si personne n'a su répondre.
private method(Place[]?) askNames(name: string) {
    if (name.endsWith(".local")) {          // les appareils du réseau local répondent eux-mêmes
        return askServer(NameServer { place: Place { isV6: false, bytes: [224, 0, 0, 251] }, port: 5353 }, name, 2.0, true) ?? [];
    }
    let book = readBook();
    let isWhole = name.endsWith(".");
    let ended = if (isWhole) [] else book.ends.map(end => "${name}.${end}");
    let names = if (isWhole) [name.substring(0, name.length - 1)] else if (name.split('.').length > book.dots) [name] + ended else ended + [name];
    var isKnown = true;
    for (let one in names) {
        let found = askBook(book, one);
        if (isStopped()) { return null; }
        if (found == null) { isKnown = false; } else if (found.length > 0) { return found; }
    }
    return if (isKnown) [] else null;
}
private method(Place[]?) askBook(book: Book, name: string) {
    for (let turn in 1..book.turns) {
        for (let server in book.servers) {
            let found = askServer(server, name, book.patience, false);
            if (found != null || isStopped()) { return found; }
        }
    }
    return null;
}

// La question « quelle est l'adresse de ce nom ? », telle qu'elle s'envoie. `kind` : 1 pour l'IPv4, 28 pour l'IPv6. Vide si ce nom ne peut pas exister.
private method(int[]) writeQuestion(name: string, kind: int) {
    system(CALL_RANDOM, room() + SCRATCH, 2, 0);    // un numéro au hasard : personne d'autre ne peut répondre à la place du serveur
    let bytes = [peek1(room() + SCRATCH), peek1(room() + SCRATCH + 1), 1, 0, 0, 1, 0, 0, 0, 0, 0, 0];
    for (let part in name.split('.')) {
        let letters = part.toBytes();
        if (letters.length == 0 || letters.length > 63) { return []; }
        bytes.push(letters.length);
        bytes.pushAll(letters);
    }
    bytes.pushAll([0, 0, kind, 0, 1]);
    return if (bytes.length > 271) [] else bytes;
}

// Ce qu'a envoyé un serveur. Rien ne dit qu'il est bien fait : au-delà de la fin, on ne lit que des zéros.
private class Packet {
    let bytes: int[];
    var at: int = 0;
    var isCut: bool = false;                // il s'arrête trop tôt

    method(int) next() {
        at++;
        if (at > bytes.length) { isCut = true; return 0; }
        return bytes[at - 1];
    }
    method(int) two() {
        let high = next();
        return high << 8 | next();
    }
    method skip(count: int) {
        at += count;
        if (at > bytes.length) { isCut = true; }
    }
    method skipName() {
        while (!isCut) {
            let size = next();
            if (size >= 0xC0) { next(); return; }       // la suite est déjà écrite plus haut
            if (size == 0) { return; }
            skip(size);
        }
    }
}

private let WHOLE = 0;                      // la réponse a tout dit
private let UNKNOWN = 1;                    // ce n'est pas la réponse à cette question
private let UNABLE = 2;                     // ce serveur n'a pas pu répondre
private let SHORTENED = 3;                  // le reste ne tenait pas dans un message

// Lit la réponse à cette question, et ajoute à `found` les adresses qu'elle donne.
private method(int) readAnswer(bytes: int[], question: int[], found: Place[]) {
    if (bytes.length < question.length || bytes[0] != question[0] || bytes[1] != question[1] || bytes[2] & 0x80 == 0) { return UNKNOWN; }
    let lower = (b: int) => if (b >= 65 && b <= 90) b + 32 else b;
    for (let i in 12..<question.length) { if (lower(bytes[i]) != lower(question[i])) { return UNKNOWN; } }
    if (bytes[2] & 2 != 0) { return SHORTENED; }
    let error = bytes[3] & 15;
    if (error != 0) { return if (error == 3) WHOLE else UNABLE; }       // 3 : ce nom n'existe pas
    let p = Packet { bytes: bytes };
    p.skip(6);
    let count = p.two();
    p.skip(question.length - 8);
    let kind = question[question.length - 3];
    for (let i in 0..<count) {
        p.skipName();
        let sort = p.two();
        p.skip(6);
        let size = p.two();
        let from = p.at;
        p.skip(size);
        if (p.isCut) { return UNABLE; }
        if (sort == kind && size == (if (kind == 1) 4 else 16)) { found.push(Place { isV6: kind == 28, bytes: bytes.slice(from, from + size) }); }
    }
    return WHOLE;
}

private method(int[]) bytesAt(from: int, count: int) {
    let bytes: int[] = [];
    for (let i in 0..<count) { bytes.push(peek1(from + i)); }
    return bytes;
}

// Pose les deux questions à ce serveur : l'IPv4 et l'IPv6. null s'il n'a pas su répondre. `isNear` : on les pose à tous les appareils du réseau
// local, et celui qui répond n'est pas celui à qui l'on écrit.
private method(Place[]?) askServer(server: NameServer, name: string, patience: double, isNear: bool) {
    let questions = (if (isNear) [1] else [1, 28]).map(kind => writeQuestion(name, kind));
    if (questions[0].length == 0) { return []; }
    let file = openSocket(server.place.isV6, true);
    if (file < 0) { return null; }
    let at = take(32);
    let part = take(65536);
    let size = writePlace(at, server.place, server.port);
    let answers = [-1; questions.length];
    let found: Place[] = [];
    if (isNear || connectSocket(file, at, size) == 0) {
        for (let q in questions) {
            for (let i, b in q) { poke1(part + i, b); }
            sendPart(file, part, q.length, if (isNear) at else 0, if (isNear) size else 0);
        }
        var end = seconds() + patience;
        while (answers.contains(-1) && waitFile(file, CAN_READ, max(end - seconds(), 0.0)) > 0) {
            let count = receivePart(file, part, 65536, 0);
            if (count < 0 && count != INTERRUPTED && count != NOT_NOW) { break; }       // personne à cette adresse
            let bytes = bytesAt(part, max(count, 0));
            for (let i, q in questions) {
                if (answers[i] >= 0) { continue; }
                var answer = readAnswer(bytes, q, found);
                if (answer == UNKNOWN) { continue; }
                if (answer == SHORTENED) { answer = askWhole(server, q, found, patience); }
                answers[i] = answer;
                if (found.length > 0) { end = min(end, seconds() + 1.0); }      // une adresse suffit : on n'attend plus longtemps l'autre
            }
        }
    }
    give(part, 65536);
    give(at, 32);
    closeSocket(file);
    return if (found.length > 0 || answers.all(a => a == WHOLE)) found else null;
}

// De même par une connexion, où la réponse peut être longue.
private method(int) askWhole(server: NameServer, question: int[], found: Place[], patience: double) {
    let s = netConnect(addressOf(showPlace(server.place)), server.port, patience);
    var answer = UNABLE;
    if (!hasFailed(s)) {
        let bytes = [question.length >> 8, question.length & 255] + question;
        let at = take(bytes.length);
        for (let i, b in bytes) { poke1(at + i, b); }
        let w = peek(s);
        var isGood = netSend(s, at, bytes.length);
        give(at, bytes.length);
        while (isGood && unread(w) < 2) { isGood = netFill(s, true); }
        let size = if (isGood) peek1(unreadAt(w)) << 8 | peek1(unreadAt(w) + 1) else 0;
        while (isGood && unread(w) < size + 2) { isGood = netFill(s, true); }
        if (isGood) { answer = readAnswer(bytesAt(unreadAt(w) + 2, size), question, found); }
    }
    netFree(s);
    return if (answer == WHOLE) WHOLE else UNABLE;
}
