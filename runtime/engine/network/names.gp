// --- Les adresses des ordinateurs -----------------------------------------------------------------------------
// Une adresse, telle qu'on l'écrit et telle que le système la range. linux/names.gp et windows/names.gp trouvent celle d'un nom.

private struct Place {
    isV6: bool;
    bytes: int[];                           // 4 ou 16
    zone: int = 0;                          // la carte réseau, pour une adresse IPv6 qui n'a de sens que sur le réseau local

    method(bool) isMapped() { return isV6 && bytes.slice(0, 12) == [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 255, 255]; }
    // Une adresse IPv4, telle qu'une socket IPv6 la comprend : ::ffff:192.168.1.12
    method(Place) inV6() { return if (isV6) this else Place { isV6: true, bytes: [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 255, 255] + bytes }; }
}

private method(Place) anyPlace(isV6: bool) { return Place { isV6: isV6, bytes: [0; if (isV6) 16 else 4] }; }

// Range cette adresse et ce port comme le système les attend, sur 28 octets au plus. Renvoie combien il y en a.
private method(int) writePlace(at: int, p: Place, port: int) {
    fillBytes(at, 0, 28);
    poke2(at, if (p.isV6) V6_FAMILY else 2);
    poke1(at + 2, port >> 8);
    poke1(at + 3, port);
    for (let i, b in p.bytes) { poke1(at + (if (p.isV6) 8 else 4) + i, b); }
    if (p.isV6) { poke4(at + 24, p.zone); }
    return if (p.isV6) 28 else 16;
}

private method(int) portAt(at: int) { return peek1(at + 2) << 8 | peek1(at + 3); }
private method(Place) placeAt(at: int) {
    let isV6 = peek2(at) == V6_FAMILY;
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

// D'abord celles que l'on a une chance d'atteindre, et parmi elles l'IPv6. Rien n'est envoyé : c'est le système qui sait par où il passerait.
private method(Place[]) sortPlaces(places: Place[]) {
    let ranks = places.map(p => rankOf(p));
    let sorted: Place[] = [];
    for (let rank in 0..3) { for (let i, p in places) { if (ranks[i] == rank) { sorted.push(p); } } }
    return sorted;
}
private method(int) rankOf(p: Place) {
    let file = openSocket(p.isV6, true);
    if (file < 0) { return 3; }
    let at = take(32);
    var rank = 3;
    if (connectSocket(file, at, writePlace(at, p, 9)) == 0) {
        rank = if (p.isV6) 0 else 1;
        // Une adresse IPv6 qui ne vaut que chez soi ne mène pas à un site d'Internet.
        let isPublic = (q: Place) => q.bytes[0] >> 5 == 1;
        if (p.isV6 && isPublic(p) && findOwn(file, at) && !isPublic(placeAt(at))) { rank = 2; }
    }
    give(at, 32);
    closeSocket(file);
    return rank;
}
