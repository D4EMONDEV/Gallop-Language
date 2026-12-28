// Le réseau. Ce fichier s'ajoute à un programme qui utilise l'un de ces noms. Ce qui suit est fait par runtime/engine/network : gp_net_connect y
// devient netConnect.

extern "engine" {
    private class GpSocket;
    private method(string?) gp_net_error(s: GpSocket);
    private method(GpSocket) gp_net_connect(host: string, port: int, timeout: double);
    private method gp_net_secure(s: GpSocket, host: string);
    private method(GpSocket) gp_net_listen(host: string, port: int, isUdp: bool);
    private method(GpSocket) gp_net_accept(server: GpSocket);
    private method gp_net_close(s: GpSocket);
    private method gp_net_finish(s: GpSocket);
    private method gp_net_free(s: GpSocket);
    private method gp_net_timeout(s: GpSocket, timeout: double);
    private method(int) gp_net_fd(s: GpSocket);
    private method(int) gp_net_port(s: GpSocket);
    private method(string) gp_net_peer(s: GpSocket);
    private method(int) gp_net_peer_port(s: GpSocket);
    private method gp_net_wait_any(sockets: int[], count: int, timeout: double);
    private method(int) gp_net_pull(s: GpSocket);
    private method(string?) gp_net_read_line(s: GpSocket, limit: int);
    private method(string?) gp_net_read(s: GpSocket, size: int);
    private method(string?) gp_net_read_all(s: GpSocket);
    private method(bool) gp_net_read_body(s: GpSocket, size: int, path: string?, limit: int);
    private method(int) gp_net_body_size(s: GpSocket, isLatin: bool);
    private method gp_net_body_bytes(s: GpSocket, bytes: int[]);
    private method(string) gp_net_body(s: GpSocket, isLatin: bool);
    private method(bool) gp_net_write(s: GpSocket, text: string);
    private method(bool) gp_net_write_bytes(s: GpSocket, bytes: int[]);
    private method(int) gp_net_size(text: string);
    private method(int) gp_net_file_size(path: string);
    private method(bool) gp_net_send_file(s: GpSocket, path: string, size: int);
    private method(bool) gp_net_send_to(s: GpSocket, host: string, port: int, text: string);
    private method(string?) gp_net_receive(s: GpSocket);
    private method(string) gp_net_encode(text: string, keep: string);
    private method(string) gp_net_decode(text: string, isForm: bool);
}

private let PATIENCE = 30.0;            // secondes sans aucune nouvelle d'un site
private let LONGEST_LINE = 65536;       // dans l'en-tête d'un message
private let LARGEST_BODY = 67108864;    // ce qu'un serveur web accepte de recevoir : 64 Mo

// Une panne du réseau : adresse inconnue, connexion refusée, délai dépassé... « message » en donne la raison.
exception NetworkError { message: string; }

private method fail(message: string) {
    stopHere();     // c'est peut-être que l'on arrête cette tâche : voir runtime/tasks.gp
    throw NetworkError { message: message };
}

// Une socket du moteur, rendue quand plus rien ne l'utilise.
private class Link {
    let socket: GpSocket;

    method check() {
        let problem = gp_net_error(socket);
        if (problem != null) { fail(problem); }
    }

    // Ce que le moteur vient de lire ou de faire, s'il n'a pas échoué.
    method(string?) text(text: string?) {
        check();
        return text;
    }

    method(string?) line() { return text(gp_net_read_line(socket, LONGEST_LINE)); }

    method write(text: string) {
        gp_net_write(socket, text);
        check();
    }

    destructor() { gp_net_free(socket); }
}

// --- Connexions ---

// Une connexion avec un autre programme, donnée par connect ou accept. Elle se ferme seule quand plus rien ne l'utilise.
class Connection {
    private let link: Link;
    let host: string;               // l'adresse de l'autre programme : 192.168.1.12
    let port: int;                  // et son port
    var timeout: double = 0;        // secondes d'attente au plus, avant une NetworkError ; 0 : sans limite

    constructor(link: Link) {
        this.link = link;
        host = gp_net_peer(link.socket);
        port = gp_net_peer_port(link.socket);
    }

    // La prochaine ligne reçue, sans sa fin ; null si l'autre programme a fermé la connexion.
    method(string?) readLine() { return link.text(gp_net_read_line(ready(), 0)); }

    // Exactement ce nombre d'octets ; null si l'autre programme s'arrête avant.
    method(string?) readInput(size: int) { return link.text(gp_net_read(ready(), size)); }

    // Tout ce que l'autre programme envoie, jusqu'à ce qu'il ferme la connexion.
    method(string) readAll() { return link.text(gp_net_read_all(ready())) ?? ""; }

    // Envoie ce texte. Il n'ajoute pas de fin de ligne.
    method write(text: string) {
        gp_net_timeout(link.socket, timeout);
        link.write(text);
    }

    // Ferme la connexion tout de suite. L'autre programme lit alors null.
    method close() { gp_net_close(link.socket); }

    private method(GpSocket) ready() {
        gp_net_timeout(link.socket, timeout);
        return link.socket;
    }
}

// Ce que donne listen : il attend les connexions des autres programmes.
class Server {
    private let link: Link;
    let port: int;                  // utile après listen(0), qui choisit un port libre
    var timeout: double = 0;        // secondes d'attente au plus, avant une NetworkError ; 0 : sans limite

    constructor(link: Link) {
        this.link = link;
        port = gp_net_port(link.socket);
    }

    // Attend qu'un programme se connecte.
    method(Connection) accept() {
        gp_net_timeout(link.socket, timeout);
        let other = Link { socket: gp_net_accept(link.socket) };
        other.check();
        return Connection(other);
    }

    // N'attend plus personne. Les connexions déjà ouvertes continuent.
    method close() { gp_net_close(link.socket); }
}

// Se connecte à un programme qui attend sur ce port, sur cet ordinateur (« localhost ») ou sur un autre.
method(Connection) connect(host: string, port: int) {
    let link = Link { socket: gp_net_connect(host, port, PATIENCE) };
    link.check();
    return Connection(link);
}

// Attend des connexions sur ce port, venues de n'importe quel ordinateur. Avec 0, un port libre est choisi.
method(Server) listen(port: int) { return listen("", port); }

// Attend des connexions sur ce port, par une seule adresse : listen("localhost", 7000) n'accepte que les programmes de cet ordinateur.
method(Server) listen(host: string, port: int) {
    let link = Link { socket: gp_net_listen(host, port, false) };
    link.check();
    return Server(link);
}

// --- Messages UDP ---

// Un message UDP reçu, et l'adresse à laquelle répondre.
struct UdpMessage {
    text: string;       // ce qu'il dit
    host: string;       // l'adresse de celui qui l'envoie
    port: int;          // et son port
}

// Ce que donne openUdp : il envoie et reçoit de petits messages, sans connexion. Certains peuvent se perdre.
class UdpSocket {
    private let link: Link;
    let port: int;                  // le sien, que les autres programmes doivent connaître
    var timeout: double = 0;        // secondes d'attente au plus, avant une NetworkError ; 0 : sans limite

    constructor(link: Link) {
        this.link = link;
        port = gp_net_port(link.socket);
    }

    // Envoie un message, sans savoir s'il arrivera.
    method send(host: string, port: int, text: string) {
        gp_net_timeout(link.socket, timeout);
        gp_net_send_to(link.socket, host, port, text);
        link.check();
    }

    // Attend le prochain message.
    method(UdpMessage) receive() {
        gp_net_timeout(link.socket, timeout);
        let text = link.text(gp_net_receive(link.socket)) ?? "";
        return UdpMessage { text: text, host: gp_net_peer(link.socket), port: gp_net_peer_port(link.socket) };
    }

    // Ne reçoit plus rien, et libère son port.
    method close() { gp_net_close(link.socket); }
}

// Pour recevoir des messages UDP sur ce port, et en envoyer.
method(UdpSocket) openUdp(port: int) {
    let link = Link { socket: gp_net_listen("", port, true) };
    link.check();
    return UdpSocket(link);
}

// Pour envoyer des messages UDP depuis un port libre, et recevoir les réponses.
method(UdpSocket) openUdp() { return openUdp(0); }

// --- Messages HTTP ---

// La réponse d'un site, ou celle d'un serveur web. Les noms des en-têtes reçus sont en minuscules.
struct Response {
    status: int = 200;                  // 200 : tout va bien ; 404 : cette page n'existe pas
    body: string = "";                  // le texte de la page
    headers: string[string] = [];       // ses en-têtes
    file: string? = null;               // pour serve : envoie ce fichier au lieu de « body »
    private raw: int[]? = null;         // ce qui est arrivé, si « body » n'a pas pu le garder tel quel : une image, par exemple

    // Les octets reçus, tels quels.
    method(int[]) bytes() { return raw?.copy() ?? body.toBytes(); }

    // Pour ask : la même, avec ces octets.
    method(Response) gp_keep(bytes: int[]) { return this with { raw: bytes }; }
}

// Ce qu'un navigateur demande à un serveur web.
struct Request {
    verb: string = "GET";               // GET, POST...
    path: string = "/";                 // /photos/été.png
    query: string[string] = [];         // ce qui suit « ? » : ?mot=chat donne ["mot": "chat"]
    headers: string[string] = [];       // leurs noms sont en minuscules
    body: string = "";                  // ce qu'il envoie
    host: string = "";                  // l'adresse du visiteur
    private raw: int[]? = null;         // ce qu'il envoie, si « body » n'a pas pu le garder tel quel

    // Les octets qu'il envoie, tels quels : une image, une archive...
    method(int[]) bytes() { return raw?.copy() ?? body.toBytes(); }

    // Pour serve : la même, avec ces octets.
    method(Request) gp_keep(bytes: int[]) { return this with { raw: bytes }; }

    // Les réponses d'un formulaire envoyé par POST.
    method(string[string]) form() { return parseQuery(body); }
}

// Un mot à mettre dans une adresse : "thé & café" donne "th%C3%A9%20%26%20caf%C3%A9".
method(string) urlEncode(text: string) { return gp_net_encode(text, "-._~"); }

// mot=chat&page=2
private method(string[string]) parseQuery(text: string) {
    let found: string[string] = [];
    for (let part in text.split('&')) {
        if (part == "") { continue; }
        let at = part.indexOf('=') ?? part.length;
        found[gp_net_decode(part.substring(0, at), true)] = gp_net_decode(part.substring(min(at + 1, part.length)), true);
    }
    return found;
}

private method(string) reason(status: int) {
    return match (status) {
        200 => "OK"; 201 => "Created"; 202 => "Accepted"; 204 => "No Content"; 206 => "Partial Content";
        301 => "Moved Permanently"; 302 => "Found"; 303 => "See Other"; 304 => "Not Modified"; 307 => "Temporary Redirect"; 308 => "Permanent Redirect";
        400 => "Bad Request"; 401 => "Unauthorized"; 403 => "Forbidden"; 404 => "Not Found"; 405 => "Method Not Allowed"; 409 => "Conflict";
        413 => "Content Too Large"; 418 => "I'm a teapot"; 422 => "Unprocessable Content"; 429 => "Too Many Requests"; 431 => "Request Header Fields Too Large";
        500 => "Internal Server Error"; 501 => "Not Implemented"; 502 => "Bad Gateway"; 503 => "Service Unavailable";
        else => "";
    };
}

// Une fin de ligne dans un en-tête permettrait d'en ajouter d'autres.
private method(string) oneLine(text: string) { return text.replace("\r", " ").replace("\n", " ").trim(); }

private method(bool) hasHeader(headers: string[string], name: string) {
    for (let key, _ in headers) { if (key.toLower() == name) { return true; } }
    return false;
}

private method(string) writeHeaders(headers: string[string]) {
    let lines: string[] = [];
    for (let name, value in headers) { lines.push("${oneLine(name).replace(":", "").replace(" ", "")}: ${oneLine(value)}\r\n"); }
    return lines.join("");
}

// Lit les en-têtes jusqu'à la ligne vide. Ceux qui se répètent se suivent dans la même valeur.
private method(string[string]) readHeaders(link: Link) {
    let headers: string[string] = [];
    var size = 0;
    while (true) {
        let line = link.line();
        if (line == null) { fail("la connexion a été coupée avant la fin"); return headers; }
        if (line == "") { return headers; }
        size += line.length;
        if (size > LONGEST_LINE) { fail("en-tête trop long"); }
        let at = line.indexOf(':');
        if (at == null) { continue; }
        let name = line.substring(0, at).trim().toLower();
        let value = line.substring(at + 1).trim();
        let before = headers[name];
        headers[name] = if (before == null) value else "${before}, ${value}";
    }
}

// La taille du texte qui suit ces en-têtes : -2 s'il arrive par morceaux, null s'ils n'en disent rien.
private method(int?) bodySize(headers: string[string]) {
    let coding = headers["transfer-encoding"];
    if (coding != null && coding.toLower() != "identity") {
        if (!coding.toLower().endsWith("chunked")) { fail("réponse incompréhensible"); }
        return -2;
    }
    let text = headers["content-length"];
    if (text == null) { return null; }
    let size = text.split(',')[0].trim().toInt();   // parfois répétée
    if (size == null || size < 0) { fail("réponse incompréhensible"); }
    return size;
}

// Le type d'un texte dont rien ne dit ce qu'il est.
private method(string) typeOfText(text: string) {
    let start = text.substring(0, min(text.length, 200)).trim();
    return if (start.startsWith("<")) "text/html; charset=utf-8"
        else if (start.startsWith("{") || start.startsWith("[")) "application/json"
        else "text/plain; charset=utf-8";
}

private method(string) typeOfFile(path: string) {
    return match (path.split('.').pop().toLower()) {
        "html", "htm" => "text/html; charset=utf-8";
        "css" => "text/css; charset=utf-8";
        "js", "mjs" => "text/javascript; charset=utf-8";
        "txt", "md", "gp" => "text/plain; charset=utf-8";
        "json" => "application/json";
        "svg" => "image/svg+xml";
        "png" => "image/png";
        "jpg", "jpeg" => "image/jpeg";
        "gif" => "image/gif";
        "webp" => "image/webp";
        "ico" => "image/x-icon";
        "pdf" => "application/pdf";
        "mp3" => "audio/mpeg";
        "mp4" => "video/mp4";
        "wasm" => "application/wasm";
        else => "application/octet-stream";
    };
}

// --- Demander une page ---

private struct Address {
    isSecure: bool;
    host: string;
    port: int;
    target: string;                     // /page?mot=chat

    method(string) site() {
        let name = if (host.contains(':')) "[${host}]" else host;
        return if (port == (if (isSecure) 443 else 80)) name else "${name}:${port}";
    }
}

private method(Address) parseUrl(url: string) {
    let text = url.trim();
    let start = text.toLower();
    let isSecure = start.startsWith("https://");
    if (!isSecure && !start.startsWith("http://")) { fail("adresse incomplète : « ${text} » ; elle commence par http:// ou https://"); }
    let rest = text.substring(if (isSecure) 8 else 7).split('#')[0];
    let slash = rest.indexOf('/') ?? rest.length;
    let end = min(slash, rest.indexOf('?') ?? rest.length);
    let site = rest.substring(0, end);
    var target = rest.substring(end);
    if (!target.startsWith("/")) { target = "/" + target; }
    if (site.contains('@')) { fail("un nom et un mot de passe dans l'adresse ne sont pas acceptés ; utilisez l'en-tête Authorization"); }
    var host = site;
    var port: int? = if (isSecure) 443 else 80;
    let close = if (site.startsWith("[")) site.indexOf(']') else null;     // [::1]:8080
    let colon = site.substring(close ?? 0).indexOf(':');
    if (colon != null) {
        host = site.substring(0, (close ?? 0) + colon);
        port = site.substring((close ?? 0) + colon + 1).toInt();
    }
    if (close != null) { host = site.substring(1, close); }
    if (host == "" || port == null) { fail("adresse incorrecte : « ${text} »"); return Address { isSecure: isSecure, host: "", port: 0, target: "" }; }
    return Address { isSecure: isSecure, host: host, port: port, target: gp_net_encode(target, "-._~:/?[]@!$&'()*+,;=%") };
}

// L'adresse où mène une redirection, qui peut être écrite à partir de la précédente.
private method(string) follow(from: Address, to: string) {
    if (to.split('/')[0].split('?')[0].contains(':')) { return to; }     // https://..., ou un autre début que parseUrl refusera
    let scheme = if (from.isSecure) "https:" else "http:";
    if (to.startsWith("//")) { return scheme + to; }
    let path = from.target.split('?')[0];
    let folder = path.substring(0, path.length - path.split('/').pop().length);
    return "${scheme}//${from.site()}${if (to.startsWith("/")) "" else if (to.startsWith("?")) path else folder}${to}";
}

// Demande une page, en suivant les redirections. `path` : le fichier où la ranger, plutôt que dans la réponse.
private method(Response) ask(verb: string, url: string, body: string, bytes: int[]?, headers: string[string], path: string?) {
    var action = oneLine(verb).toUpper();
    if (action == "" || action.contains(' ')) { fail("méthode impossible : « ${verb} »"); }
    var address = parseUrl(url);
    var text = body;
    var raw = bytes;                    // au lieu du texte
    let sent = headers.copy();
    for (let turn in 0..10) {
        let link = Link { socket: gp_net_connect(address.host, address.port, PATIENCE) };
        link.check();
        if (address.isSecure) {
            gp_net_secure(link.socket, address.host);
            link.check();
        }
        var head = "${action} ${address.target} HTTP/1.1\r\n";
        if (!hasHeader(sent, "host")) { head += "Host: ${address.site()}\r\n"; }
        if (!hasHeader(sent, "user-agent")) { head += "User-Agent: Gallop\r\n"; }
        if (!hasHeader(sent, "accept")) { head += "Accept: */*\r\n"; }
        if (raw != null || text != "" || action is "POST" or "PUT" or "PATCH") {
            head += "Content-Length: ${raw?.length ?? gp_net_size(text)}\r\n";
            if (!hasHeader(sent, "content-type")) { head += "Content-Type: ${if (raw != null) "application/octet-stream" else typeOfText(text)}\r\n"; }
        }
        link.write("${head}Connection: close\r\n${writeHeaders(sent)}\r\n${text}");
        if (raw != null) {
            gp_net_write_bytes(link.socket, raw);
            link.check();
        }

        var status = 100;
        var received: string[string] = [];
        while (status >= 100 && status < 200) {     // « j'ai bien reçu le début » : la vraie réponse suit
            let line = link.line();
            let words = (line ?? "").split(' ');
            let code = if (words.length > 1 && words[0].startsWith("HTTP/")) words[1].toInt() else null;
            if (line == null) { fail("${address.host} a fermé la connexion sans répondre"); }
            if (code == null || code < 100 || code > 999) { fail("${address.host} ne parle pas HTTP"); return Response { }; }
            status = code;
            received = readHeaders(link);
        }
        let next = received["location"];
        let moves = match (status) { 301, 302, 303, 307, 308 => true; else => false; };
        if (moves && next != null && turn < 10) {
            let before = address;
            address = parseUrl(follow(before, next));
            if (status == 303 && action != "HEAD" || action == "POST" && status < 303) {
                action = "GET";
                text = "";
                raw = null;
                for (let name, _ in sent.copy()) { if (name.toLower().startsWith("content-")) { sent.remove(name); } }
            }
            if (address.host != before.host || address.port != before.port || before.isSecure && !address.isSecure) {
                for (let name, _ in sent.copy()) {      // un secret ne suit pas chez un autre
                    match (name.toLower()) { "authorization", "cookie", "host" => sent.remove(name); else => { } }
                }
            }
            continue;
        }
        if (moves && next != null) { fail("trop de redirections à partir de ${url}"); }
        if (path != null && (status < 200 || status > 299)) { fail("${address.host} répond ${status} ${reason(status)} pour ${url}"); }
        let isEmpty = action == "HEAD" || status is 204 or 304;
        gp_net_read_body(link.socket, if (isEmpty) 0 else bodySize(received) ?? -1, path, 0);
        link.check();
        let kind = (received["content-type"] ?? "").toLower();
        let isLatin = kind.contains("iso-8859-1") || kind.contains("latin1") || kind.contains("windows-1252");
        if (path != null) { return Response { status: status, headers: received }; }
        let size = gp_net_body_size(link.socket, isLatin);
        let kept = [0; max(size, 0)];
        if (size > 0) { gp_net_body_bytes(link.socket, kept); }
        let response = Response { status: status, headers: received, body: gp_net_body(link.socket, isLatin) };
        return if (size > 0) response.gp_keep(kept) else response;
    }
    return Response { };
}

// La page à cette adresse. Un site qui répond « 404 » a répondu : c'est à « status » de le dire.
method(Response) httpGet(url: string) { return ask("GET", url, "", null, [], null); }

// Envoie ce texte à cette adresse, et donne la réponse.
method(Response) httpPost(url: string, body: string) { return ask("POST", url, body, null, [], null); }

// Une demande dont on choisit tout : httpRequest("PUT", url, texte, ["Accept": "application/json"]).
method(Response) httpRequest(verb: string, url: string, body: string, headers: string[string]) {
    return ask(verb, url, body, null, headers, null);
}

// De même avec des octets, comme ceux d'une image : httpRequest("PUT", url, readBytes("photo.png")!, []).
method(Response) httpRequest(verb: string, url: string, bytes: int[], headers: string[string]) {
    return ask(verb, url, "", bytes, headers, null);
}

// Range dans un fichier ce qui se trouve à cette adresse, même une image. Le fichier n'est écrit que si tout est arrivé.
method download(url: string, path: string) {
    let part = "${path}.part";
    try {
        ask("GET", url, "", null, [], part);
        deleteFile(path);
        if (!moveFile(part, path)) { fail("impossible d'écrire « ${path} »"); }
    } finally {
        deleteFile(part);
    }
}
