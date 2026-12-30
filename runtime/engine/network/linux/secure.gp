// --- https -----------------------------------------------------------------------------------------------------
// Le secret et les certificats sont l'affaire d'OpenSSL, déjà installée sur presque tous les ordinateurs, et que le système tient à jour. Elle n'est
// chargée que si une adresse https sert vraiment.

private let TLS_FUNCTIONS = ["TLS_client_method", "SSL_CTX_new", "SSL_CTX_ctrl", "SSL_CTX_set_default_verify_paths", "SSL_CTX_set_verify", "SSL_new",
    "SSL_free", "SSL_set_fd", "SSL_ctrl", "SSL_set1_host", "SSL_get0_param", "X509_VERIFY_PARAM_set1_ip_asc", "SSL_connect", "SSL_read", "SSL_write",
    "SSL_shutdown", "SSL_get_error", "SSL_get_verify_result", "X509_verify_cert_error_string", "ERR_clear_error"];
private let TLS_METHOD = 0;                 // leur place dans cette liste
private let CONTEXT_NEW = 1;
private let CONTEXT_CONTROL = 2;
private let CONTEXT_PATHS = 3;
private let CONTEXT_VERIFY = 4;
private let SSL_NEW = 5;
private let SSL_FREE = 6;
private let SSL_FILE = 7;
private let SSL_CONTROL = 8;
private let SSL_HOST = 9;
private let SSL_PARAM = 10;
private let PARAM_IP = 11;
private let SSL_CONNECT = 12;
private let SSL_READ = 13;
private let SSL_WRITE = 14;
private let SSL_SHUTDOWN = 15;
private let SSL_ERROR = 16;
private let SSL_VERIFIED = 17;
private let WHY_REFUSED = 18;
private let CLEAR_ERRORS = 19;
private let TLS_CONTEXT = 20;               // puis ce qui sert à toutes les connexions

private let TLS_ENDED = -6;                 // l'autre a fini, proprement

private method(int) openSsl(which: int, a: int, b: int, c: int, d: int) { return callC(peek(Shared.tls + which * 8), a, b, c, d); }

// Renvoie ce qui empêche de s'en servir, ou null.
private method(string?) loadTls() {
    needLibc();
    lock(SECRETS);
    let problem = if (Shared.tls == 0) findTls() else null;
    unlock(SECRETS);
    return problem;
}
private method(string?) findTls() {
    var library = 0;
    for (let name in ["libssl.so.3", "libssl.so.1.1", "libssl.so"]) {
        if (library == 0) { library = callLibc(C_DLOPEN, addressOf(name) + TEXT, 2, 0, 0); }
    }
    if (library == 0) { return "https demande OpenSSL, qui n'est pas installé sur cet ordinateur"; }
    let table = newBlock((TLS_CONTEXT + 1) * 8);
    for (let i, name in TLS_FUNCTIONS) {
        let code = callLibc(C_DLSYM, library, addressOf(name) + TEXT, 0, 0);
        if (code == 0) { return "cette version d'OpenSSL ne convient pas : ${name} y manque"; }
        poke(table + i * 8, code);
    }
    let context = callC(peek(table + CONTEXT_NEW * 8), callC(peek(table), 0, 0, 0, 0), 0, 0, 0);
    if (context == 0) { return "OpenSSL ne démarre pas"; }
    poke(table + TLS_CONTEXT * 8, context);
    Shared.tls = table;
    openSsl(CONTEXT_CONTROL, context, 123, 0x0303, 0);      // au moins TLS 1.2
    openSsl(CONTEXT_PATHS, context, 0, 0, 0);
    openSsl(CONTEXT_VERIFY, context, 1, 0, 0);              // un certificat douteux est toujours refusé
    return null;
}

// Renvoie ce que donne cette fonction d'OpenSSL, ou l'opposé du numéro de l'erreur. OpenSSL écrit elle-même sur la socket : si l'autre est parti, le
// signal 13 arrêterait le programme ; il est donc retenu pendant ce temps.
private method(int) callTls(s: int, which: int, at: int, count: int) {
    let tls = peek(peek(s) + TLS);
    let masks = room() + SCRATCH;
    poke(masks, 0x1000);
    poke(masks + 24, 0);
    poke(masks + 32, 0);
    system(CALL_HELD_SIGNALS, masks + 16, 8, 0);
    let wasWaiting = peek(masks + 16) & 0x1000 != 0;
    systemLong(CALL_HOLD_SIGNALS, 0, masks, masks + 8, 8, 0, 0);
    openSsl(CLEAR_ERRORS, 0, 0, 0, 0);
    let result = openSsl(which, tls, at, count, 0) << 32 >> 32;
    let error = if (result > 0) 0 else openSsl(SSL_ERROR, tls, result, 0, 0) << 32 >> 32;
    system(CALL_HELD_SIGNALS, masks + 16, 8, 0);
    if (!wasWaiting && peek(masks + 16) & 0x1000 != 0) { systemLong(CALL_TAKE_SIGNAL, masks, 0, masks + 24, 8, 0, 0); }
    systemLong(CALL_HOLD_SIGNALS, 2, masks + 8, 0, 8, 0, 0);
    return if (result > 0) result else -error;
}

// Le résultat de callTls : vrai s'il faut refaire l'appel, après avoir attendu.
private method(bool) waitTls(s: int, result: int) {
    return if (result == -2) netWait(s, CAN_READ) else result == -3 && netWait(s, CAN_WRITE);
}

// Ce qui arrive : combien d'octets, 0 si l'autre a fini, AGAIN ou BROKEN.
private method(int) readTls(s: int, to: int, size: int) {
    let count = callTls(s, SSL_READ, to, size);
    if (waitTls(s, count)) { return AGAIN; }
    if (hasFailed(s)) { return BROKEN; }
    if (count < 0 && count != TLS_ENDED) { netFail(s, "la connexion a été coupée"); return BROKEN; }
    return max(count, 0);
}
private method(int) writeTls(s: int, from: int, count: int) {
    let sent = callTls(s, SSL_WRITE, from, count);
    if (waitTls(s, sent)) { return AGAIN; }
    if (hasFailed(s)) { return BROKEN; }
    if (sent <= 0) { netFail(s, reasonOf(32)); return BROKEN; }
    return sent;
}

private method endTls(s: int) {
    callTls(s, SSL_SHUTDOWN, 0, 0);
    openSsl(SSL_FREE, peek(peek(s) + TLS), 0, 0, 0);
    poke(peek(s) + TLS, 0);
}

// Rend cette connexion secrète, après avoir vérifié que l'autre est bien celui qu'il dit.
private method netSecure(s: int, host: int) {
    let w = peek(s);
    let name = sharedText(host);
    let problem = loadTls();
    let tls = if (problem == null) openSsl(SSL_NEW, peek(Shared.tls + TLS_CONTEXT * 8), 0, 0, 0) else 0;
    if (tls == 0) {
        netFail(s, problem ?? "OpenSSL ne démarre pas");
        netClose(s);
        return;
    }
    poke(w + TLS, tls);
    if (parsePlace(name) != null) { openSsl(PARAM_IP, openSsl(SSL_PARAM, tls, 0, 0, 0), host + TEXT, 0, 0); }
    else {
        openSsl(SSL_CONTROL, tls, 55, 0, host + TEXT);        // le nom du site voulu, si plusieurs partagent cette adresse
        openSsl(SSL_HOST, tls, host + TEXT, 0, 0);
    }
    openSsl(SSL_FILE, tls, peek(w + FILE), 0, 0);
    while (true) {
        let result = callTls(s, SSL_CONNECT, 0, 0);
        if (result > 0) { return; }
        if (!waitTls(s, result)) { break; }
    }
    let why = openSsl(SSL_VERIFIED, tls, 0, 0, 0);
    if (!hasFailed(s)) {
        netFail(s, if (why == 0) "${name} ne répond pas en https" else "le certificat de ${name} est refusé : ${whyRefused(why)}");
    }
    openSsl(SSL_FREE, tls, 0, 0, 0);
    poke(w + TLS, 0);
    netClose(s);
}

private method(string) whyRefused(why: int) {
    return match (why) {
        9 => "il n'est pas encore valable";
        10 => "il a expiré";
        18, 19, 20, 21 => "aucune autorité connue ne l'a signé";
        62, 64 => "il appartient à un autre site";
        else => textAt(textFromC(openSsl(WHY_REFUSED, why, 0, 0, 0)));
    };
}
