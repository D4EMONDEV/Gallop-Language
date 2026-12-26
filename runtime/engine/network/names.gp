// --- Les adresses des ordinateurs -----------------------------------------------------------------------------
// Trouve l'adresse qui correspond à un nom, comme « exemple.fr » : dans /etc/hosts, puis auprès des serveurs de noms que donne
// /etc/resolv.conf, ou des appareils du réseau local si le nom finit par « .local ».

private struct Place {
    isV6: bool;
    bytes: int[];                           // 4 ou 16
    zone: int = 0;                          // la carte réseau, pour une adresse IPv6 qui n'a de sens que sur le réseau local

    method(bool) isMapped() { return isV6 && bytes.slice(0, 12) == [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 255, 255]; }
    // Une adresse IPv4, telle qu'une socket IPv6 la comprend : ::ffff:192.168.1.12
    method(Place) inV6() { return if (isV6) this else Place { isV6: true, bytes: [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 255, 255] + bytes }; }
}

private method(Place) anyPlace(isV6: bool) { return Place { isV6: isV6, bytes: [0; if (isV6) 16 else 4] }; }

// Range cette adresse et ce port comme Linux les attend, sur 28 octets au plus. Renvoie combien il y en a.
private method(int) writePlace(at: int, p: Place, port: int) {
    fillBytes(at, 0, 28);
    poke2(at, if (p.isV6) 10 else 2);
    poke1(at + 2, port >> 8);
    poke1(at + 3, port);
    for (let i, b in p.bytes) { poke1(at + (if (p.isV6) 8 else 4) + i, b); }
    if (p.isV6) { poke4(at + 24, p.zone); }
    return if (p.isV6) 28 else 16;
}

private method(int) portAt(at: int) { return peek1(at + 2) << 8 | peek1(at + 3); }
private method(Place) placeAt(at: int) {
    let isV6 = peek2(at) == 10;
    let bytes: int[] = [];
    for (let i in 0..<(if (isV6) 16 else 4)) { bytes.push(peek1(at + (if (isV6) 8 else 4) + i)); }
    let p = Place { isV6: isV6, bytes: bytes, zone: if (isV6) peek4(at + 24) else 0 };
    return if (p.isMapped()) Place { isV6: false, bytes: bytes.slice(12) } else p;
}

// 192.168.1.12, ou 2001:db8::1 : la plus longue suite de zéros d'une adresse IPv6 ne s'écrit pas.
private method(string) showPlace(p: Place) {
    if (!p.isV6) { return p.bytes.map(b => "${b}").join("."); }
    let groups: int[] = [];
    for (let i in 0..<8) { groups.push(p.bytes[2 * i] << 8 | p.bytes[2 * i + 1]); }
    var first = 0;
    var most = 1;                           // un seul zéro s'écrit
    for (let i in 0..<8) {
        var count = 0;
        while (i + count < 8 && groups[i + count] == 0) { count++; }
        if (count > most) { first = i; most = count; }
    }
    let show = (from: int, to: int) => groups.slice(from, to).map(g => g.toHex()).join(":");
    let text = if (most == 1) show(0, 8) else "${show(0, first)}::${show(first + most, 8)}";
    return if (p.zone == 0) text else "${text}%${zoneName(p.zone)}";
}

private method(string) zoneName(zone: int) {
    for (let name in listFolder("/sys/class/net") ?? []) { if (zoneOf(name) == zone) { return name; } }
    return "${zone}";
}
private method(int?) zoneOf(name: string) {
    if (name == "" || name.contains("/")) { return null; }
    return wholeNumber(name, 10, 9) ?? wholeNumber((readFile("/sys/class/net/${name}/ifindex") ?? "").trim(), 10, 9);
}

private method(int[]?) parseV4(text: string) {
    let bytes: int[] = [];
    for (let part in text.split('.')) {
        let n = wholeNumber(part, 10, 3);
        if (n == null || n > 255) { return null; }
        bytes.push(n);
    }
    return if (bytes.length == 4) bytes else null;
}

// Les octets d'une moitié d'adresse IPv6, dont la fin peut être une adresse IPv4.
private method(int[]?) parseGroups(text: string, isEnd: bool) {
    let bytes: int[] = [];
    if (text == "") { return bytes; }
    let parts = text.split(':');
    for (let i, part in parts) {
        if (isEnd && i == parts.length - 1 && part.contains(".")) {
            let end = parseV4(part);
            if (end == null) { return null; }
            bytes.pushAll(end);
            continue;
        }
        let n = if (part.length > 4) null else wholeNumber(part, 16, 4);
        if (n == null) { return null; }
        bytes.pushAll([n >> 8, n & 255]);
    }
    return bytes;
}

// Une adresse écrite en chiffres ; null si c'est un nom.
private method(Place?) parsePlace(text: string) {
    if (let bytes = parseV4(text)) { return Place { isV6: false, bytes: bytes }; }
    let percent = text.indexOf('%') ?? text.length;
    let zone = if (percent == text.length) 0 else zoneOf(text.substring(percent + 1));
    let halves = text.substring(0, percent).split("::");
    if (!text.contains(":") || halves.length > 2 || zone == null) { return null; }
    let start = parseGroups(halves[0], halves.length == 1);
    let end = if (halves.length == 1) [] else parseGroups(halves[1], true);
    if (start == null || end == null) { return null; }
    let missing = 16 - start.length - end.length;
    if (if (halves.length == 1) missing != 0 else missing < 2) { return null; }
    return Place { isV6: true, bytes: start + [0; missing] + end, zone: zone };
}

// --- Trouver une adresse ---

private method(string[]) wordsOf(line: string) { return line.split('#')[0].replace("\t", " ").split(' ').filter(w => w != ""); }

// Les adresses de cet ordinateur ; aucune, avec une raison, si l'on n'en trouve pas. `family` : 4 ou 6 pour n'en garder que cette sorte, ou 0.
private method(Place[]) findPlaces(s: int, host: string, port: int, family: int) {
    let isWanted = (p: Place) => family == 0 || p.isV6 == (family == 6);
    if (port < 0 || port > 65535) { netFail(s, "port impossible : ${port} ; il va de 1 à 65535"); return []; }
    let name = host.toLower();
    let here = parsePlace(name);
    let isName = name != "" && name.all(c => c >= 'a' && c <= 'z' || c >= '0' && c <= '9' || c == '-' || c == '_' || c == '.');
    var found: Place[]? = if (here != null) [here] else if (isName) knownPlaces(name) else [];
    if (isName && found == []) { found = askNames(name); }
    let kept = (found ?? []).filter(isWanted);
    if (kept.length > 0) { return if (kept.length == 1) kept else sortPlaces(kept); }
    netFail(s, if (isStopped()) reasonOf(4) else if (found == null) "adresse introuvable, peut-être faute de réseau : ${host}" else "adresse inconnue : ${host}");
    return [];
}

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

// D'abord celles que l'on a une chance d'atteindre, et parmi elles l'IPv6. Rien n'est envoyé : c'est Linux qui sait par où il passerait.
private method(Place[]) sortPlaces(places: Place[]) {
    let ranks = places.map(p => rankOf(p));
    let sorted: Place[] = [];
    for (let rank in 0..3) { for (let i, p in places) { if (ranks[i] == rank) { sorted.push(p); } } }
    return sorted;
}
private method(int) rankOf(p: Place) {
    let file = openSocket(p.isV6, MESSAGES_ONLY);
    if (file < 0) { return 3; }
    let at = take(32);
    var rank = 3;
    if (system(42, file, at, writePlace(at, p, 9)) == 0) {
        rank = if (p.isV6) 0 else 1;
        poke4(at + 28, 28);
        // Une adresse IPv6 qui ne vaut que chez soi ne mène pas à un site d'Internet.
        let isPublic = (q: Place) => q.bytes[0] >> 5 == 1;
        if (p.isV6 && isPublic(p) && system(51, file, at, at + 28) == 0 && !isPublic(placeAt(at))) { rank = 2; }
    }
    give(at, 32);
    system(3, file, 0, 0);
    return rank;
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
    system(318, room() + SCRATCH, 2, 0);    // un numéro au hasard : personne d'autre ne peut répondre à la place du serveur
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
    let file = openSocket(server.place.isV6, MESSAGES_ONLY);
    if (file < 0) { return null; }
    let at = take(32);
    let part = take(65536);
    let size = writePlace(at, server.place, server.port);
    let answers = [-1; questions.length];
    let found: Place[] = [];
    if (isNear || system(42, file, at, size) == 0) {
        for (let q in questions) {
            for (let i, b in q) { poke1(part + i, b); }
            systemLong(44, file, part, q.length, 0x4000, if (isNear) at else 0, if (isNear) size else 0);
        }
        var end = seconds() + patience;
        while (answers.contains(-1) && waitFile(file, CAN_READ, max(end - seconds(), 0.0)) > 0) {
            let count = system(0, file, part, 65536);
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
    system(3, file, 0, 0);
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
