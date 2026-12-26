// --- https, sous Windows ---------------------------------------------------------------------------------------
// Le secret et les certificats sont l'affaire de Windows, qui les tient à jour : rien n'est à installer. Il ne fait que traduire des octets : c'est
// à nous de les envoyer et de les recevoir.

// Ce que l'on garde d'une connexion secrète.
private let CONTEXT = 0;                    // ce que Windows en retient
private let HEAD = 16;                      // la place à laisser avant ce que l'on envoie, puis après
private let TAIL = 24;
private let BIGGEST = 32;                      // et le plus que l'on puisse envoyer à la fois
private let RAW = 40;                       // les octets reçus et pas encore traduits, leur nombre, puis la place prise
private let HAS_CONTEXT = 64;
private let TLS_SIZE = 72;

// Les morceaux que l'on donne à Windows, et ceux qu'il rend : une description, puis quatre morceaux de 16 octets. Chacun a sa taille, sa sorte et
// son adresse.
private let PARTS_SIZE = 80;
private let EMPTY = 0;
private let DATA = 1;
private let TOKEN = 2;
private let EXTRA = 5;                      // ce qui reste de l'entrée : le début de la suite
private let TRAILER = 6;
private let HEADER = 7;

private let DONE = 0;
private let CONTINUE = 0x90312;
private let NEEDS_MORE = 0x80090318;        // il manque des octets
private let NO_OWN_NAME = 0x90320;          // le site demande qui nous sommes : on continue sans répondre
private let HAS_LEFT = 0x90317;

private method(int) partsFor(count: int) {
    let parts = newBlock(PARTS_SIZE);
    poke4(parts + 4, count);
    poke(parts + 8, parts + 16);
    return parts;
}
private method setPart(parts: int, i: int, kind: int, at: int, count: int) {
    poke4(parts + 16 + i * 16, count);
    poke4(parts + 20 + i * 16, kind);
    poke(parts + 24 + i * 16, at);
}
private method(int) partSize(parts: int, i: int) { return peek4(parts + 16 + i * 16); }
private method(int) partKind(parts: int, i: int) { return peek4(parts + 20 + i * 16); }
private method(int) partAt(parts: int, i: int) { return peek(parts + 24 + i * 16); }

// Ne garde que ce qui reste de l'entrée, selon ces morceaux.
private method keepExtra(raw: int, parts: int) {
    var left = 0;
    for (let i in 0..<peek4(parts + 4)) { if (partKind(parts, i) == EXTRA) { left = partSize(parts, i); } }
    if (left > 0) { copyBytes(peek(raw), peek(raw) + peek(raw + 8) - left, left); }
    poke(raw + 8, left);
}

// Nos réglages, les mêmes pour toutes les connexions : TLS 1.2, et c'est nous qui vérifions les certificats. Faux si Windows refuse.
private method(bool) loadTls() {
    lock(SECRETS);
    if (Shared.tls == 0) {
        let wanted = newBlock(80);
        poke4(wanted, 4);
        poke4(wanted + 56, 0x800);
        poke4(wanted + 72, 0x400018);
        let name = wideOf(cText("Microsoft Unified Security Protocol Provider"));
        let own = newBlock(24);
        if (askShort("secur32.AcquireCredentialsHandleW", [0, name, 2, 0, wanted, 0, 0, own, own + 16]) == DONE) { Shared.tls = own; } else { give(own, 24); }
        dropWide(name);
        give(wanted, 80);
    }
    unlock(SECRETS);
    return Shared.tls != 0;
}

// Reçoit la suite. Renvoie combien d'octets, 0 si l'autre est parti, AGAIN ou BROKEN.
private method(int) receiveRaw(s: int) {
    let raw = peek(peek(s) + TLS) + RAW;
    let to = roomAfter(raw, 16384);
    let count = receivePart(peek(peek(s) + FILE), to, 16384, 0);
    if (count == NOT_NOW) { return if (netWait(s, CAN_READ)) AGAIN else BROKEN; }
    if (count > 0) { poke(raw + 8, peek(raw + 8) + count); }
    return max(count, 0);
}
private method(bool) sendRaw(s: int, from: int, count: int) {
    var at = from;
    while (at < from + count) {
        let sent = sendPart(peek(peek(s) + FILE), at, from + count - at, 0, 0);
        if (sent == NOT_NOW) {
            if (!netWait(s, CAN_WRITE)) { return false; }
            continue;
        }
        if (sent < 0) { return netFail(s, reasonOf(32)); }
        at += sent;
    }
    return true;
}

// Ce qui arrive : combien d'octets, 0 si l'autre a fini, AGAIN ou BROKEN.
private method(int) readTls(s: int, to: int, size: int) {
    let t = peek(peek(s) + TLS);
    if (peek(t + RAW + 8) > 0) {
        let parts = partsFor(4);
        setPart(parts, 0, DATA, peek(t + RAW), peek(t + RAW + 8));
        let result = askShort("secur32.DecryptMessage", [t, parts, 0, 0]) & 0xFFFFFFFF;
        var count = 0;
        if (result == DONE) {
            for (let i in 0..3) {
                if (partKind(parts, i) != DATA) { continue; }
                count = min(partSize(parts, i), size);
                copyBytes(to, partAt(parts, i), count);
            }
            keepExtra(t + RAW, parts);
        }
        give(parts, PARTS_SIZE);
        if (result == DONE) { return if (count == 0) AGAIN else count; }
        if (result == HAS_LEFT) { return 0; }
        if (result != NEEDS_MORE) { netFail(s, "la connexion a été coupée"); return BROKEN; }
    }
    let count = receiveRaw(s);
    if (count == 0) { netFail(s, "la connexion a été coupée"); return BROKEN; }     // sans prévenir : il manque peut-être quelque chose
    return if (count > 0) AGAIN else count;
}

private method(int) writeTls(s: int, from: int, count: int) {
    let t = peek(peek(s) + TLS);
    let size = min(count, peek(t + BIGGEST));
    let room = peek(t + HEAD) + size + peek(t + TAIL);
    let at = take(room);
    copyBytes(at + peek(t + HEAD), from, size);
    let parts = partsFor(4);
    setPart(parts, 0, HEADER, at, peek(t + HEAD));
    setPart(parts, 1, DATA, at + peek(t + HEAD), size);
    setPart(parts, 2, TRAILER, at + peek(t + HEAD) + size, peek(t + TAIL));
    let isReady = askShort("secur32.EncryptMessage", [t, 0, parts, 0]) == DONE || netFail(s, "Windows n'a pas pu rendre ce message secret");
    let isSent = isReady && sendRaw(s, at, partSize(parts, 0) + partSize(parts, 1) + partSize(parts, 2));
    give(parts, PARTS_SIZE);
    give(at, room);
    return if (isSent) size else BROKEN;
}

// Demande à Windows la suite des présentations. `input` : ce qu'a envoyé l'autre, ou 0. Ce qu'il faut répondre est dans `output`.
private method(int) nextStep(t: int, wide: int, input: int, output: int) {
    setPart(output, 0, TOKEN, 0, 0);
    let old = if (peek(t + HAS_CONTEXT) != 0) t else 0;
    let result = askShort("secur32.InitializeSecurityContextW",
        [Shared.tls, old, wide, 0x8819C, 0, 0, input, 0, t, output, room() + SCRATCH, room() + SCRATCH + 8]) & 0xFFFFFFFF;
    if (result < 0x80000000) { poke(t + HAS_CONTEXT, 1); }
    return result;
}

// Se présenter, et convenir du secret. Faux si cela échoue ; netFail a dit pourquoi, sauf si l'autre ne parle pas https.
private method(bool) shakeHands(s: int, wide: int) {
    let t = peek(peek(s) + TLS);
    let input = partsFor(2);
    let output = partsFor(1);
    var result = CONTINUE;
    var isFirst = true;
    var isGood = true;
    while (isGood) {
        setPart(input, 0, TOKEN, peek(t + RAW), peek(t + RAW + 8));
        setPart(input, 1, EMPTY, 0, 0);
        result = nextStep(t, wide, if (isFirst) 0 else input, output);
        if (partAt(output, 0) != 0) {
            isGood = sendRaw(s, partAt(output, 0), partSize(output, 0));
            ask("secur32.FreeContextBuffer", [partAt(output, 0)]);
        }
        if (result == NO_OWN_NAME) { continue; }
        if (!isFirst && (result == DONE || result == CONTINUE)) { keepExtra(t + RAW, input); }
        isFirst = false;
        if (!isGood || result != CONTINUE && result != NEEDS_MORE) { break; }
        if (result == CONTINUE && peek(t + RAW + 8) > 0) { continue; }
        var count = AGAIN;
        while (count == AGAIN) { count = receiveRaw(s); }
        isGood = count > 0;
    }
    give(input, PARTS_SIZE);
    give(output, PARTS_SIZE);
    if (!isGood || result != DONE) { return false; }
    let sizes = newBlock(24);
    askShort("secur32.QueryContextAttributesW", [t, 4, sizes]);
    poke(t + HEAD, peek4(sizes));
    poke(t + TAIL, peek4(sizes + 4));
    poke(t + BIGGEST, peek4(sizes + 8));
    give(sizes, 24);
    return true;
}

private method endTls(s: int) {
    let t = peek(peek(s) + TLS);
    if (peek(t + HAS_CONTEXT) != 0) {
        if (peek(t + BIGGEST) > 0) {           // dire que l'on a fini, sans attendre
            let parts = partsFor(1);
            poke4(room() + SCRATCH + 16, 1);
            setPart(parts, 0, TOKEN, room() + SCRATCH + 16, 4);
            askShort("secur32.ApplyControlToken", [t, parts]);
            nextStep(t, 0, 0, parts);
            if (partAt(parts, 0) != 0) {
                sendPart(peek(peek(s) + FILE), partAt(parts, 0), partSize(parts, 0), 0, 0);
                ask("secur32.FreeContextBuffer", [partAt(parts, 0)]);
            }
            give(parts, PARTS_SIZE);
        }
        askShort("secur32.DeleteSecurityContext", [t]);
    }
    dropOctets(t + RAW);
    give(t, TLS_SIZE);
    poke(peek(s) + TLS, 0);
}

// Rend cette connexion secrète, après avoir vérifié que l'autre est bien celui qu'il dit.
private method netSecure(s: int, host: int) {
    let name = sharedText(host);
    poke(peek(s) + TLS, newBlock(TLS_SIZE));
    let wide = wideOf(host + 40);
    if (!loadTls()) { netFail(s, "Windows ne sait pas parler https"); }
    else if (shakeHands(s, wide)) {
        if (let why = whyRefused(peek(peek(s) + TLS), name, wide)) { netFail(s, "le certificat de ${name} est refusé : ${why}"); }
    }
    else if (!hasFailed(s)) { netFail(s, "${name} ne répond pas en https"); }
    dropWide(wide);
    if (hasFailed(s)) {
        poke(peek(peek(s) + TLS) + BIGGEST, 0);
        endTls(s);
        netClose(s);
    }
}

// Pourquoi ce certificat ne convient pas ; null s'il est bon.
private method(string?) whyRefused(t: int, name: string, wide: int) {
    let place = room() + SCRATCH;
    poke(place, 0);
    if (askShort("secur32.QueryContextAttributesW", [t, 0x53, place]) != DONE) { return "le site n'en a pas"; }
    let certificate = peek(place);
    let about = newBlock(136);
    let usage = about + 32;                 // il doit servir à un site
    poke(usage, cText("1.3.6.1.5.5.7.3.1"));
    poke4(about, 32);
    poke4(about + 16, 1);
    poke(about + 24, usage);
    var error = 0x800B010A;
    poke(place, 0);
    if (askShort("crypt32.CertGetCertificateChain", [0, certificate, 0, peek(certificate + 32), about, 0, 0, place]) != 0) {
        let chain = peek(place);
        let site = about + 40;
        let rules = about + 64;
        let answer = about + 80;
        poke4(site, 24);
        poke4(site + 4, 2);
        poke(site + 16, if (parsePlace(name) == null) wide else 0);         // une adresse en chiffres se vérifie à part
        poke4(rules, 16);
        poke(rules + 8, site);
        poke4(answer, 24);
        if (askShort("crypt32.CertVerifyCertificateChainPolicy", [4, chain, rules, answer]) != 0) { error = peek4(answer + 4); }
        // Expiré, annulé, mal signé, ou sans autorité connue : ne pas s'en remettre à cette seule réponse.
        if (error == 0 && peek4(chain + 4) & 0x1003D != 0) { error = 0x800B010A; }
        ask("crypt32.CertFreeCertificateChain", [chain]);
    }
    if (error == 0) { if (let p = parsePlace(name)) { if (!namesPlace(peek(certificate + 24), p.bytes)) { error = 0x800B010F; } } }
    let isEarly = error == 0x800B0101 && askShort("crypt32.CertVerifyTimeValidity", [0, peek(certificate + 24)]) < 0;
    askShort("crypt32.CertFreeCertificateContext", [certificate]);
    give(about, 136);
    return match (error) {
        0 => null;
        0x800B0101 => if (isEarly) "il n'est pas encore valable" else "il a expiré";
        0x800B0109, 0x800B010A => "aucune autorité connue ne l'a signé";
        0x800B010F => "il appartient à un autre site";
        0x800B010C => "il a été annulé";
        else => "erreur ${error.toHex()} de Windows";
    };
}

// Ce certificat est-il celui de l'ordinateur qui a cette adresse ? Les siennes sont dans une liste à part.
private method(bool) namesPlace(about: int, bytes: int[]) {
    let found = ask("crypt32.CertFindExtension", [cText("2.5.29.17"), peek4(about + 192), peek(about + 200)]);
    let place = room() + SCRATCH;
    poke(place, 0);
    if (found == 0 || askShort("crypt32.CryptDecodeObjectEx", [1, 12, peek(found + 24), peek4(found + 16), 0x8000, 0, place, place + 8]) == 0) { return false; }
    let list = peek(place);
    var isFound = false;
    for (let i in 0..<peek4(list)) {
        let one = peek(list + 8) + i * 24;
        if (peek4(one) == 8 && peek4(one + 8) == bytes.length && sameOctets(peek(one + 16), bytes)) { isFound = true; }
    }
    ask("LocalFree", [list]);
    return isFound;
}
private method(bool) sameOctets(at: int, bytes: int[]) {
    for (let i, b in bytes) { if (peek1(at + i) != b) { return false; } }
    return true;
}
