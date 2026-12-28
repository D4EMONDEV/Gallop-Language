// Le serveur web. Ce fichier s'ajoute, avec runtime/network.gp et runtime/tasks.gp, à un programme qui utilise serve.
//
// Une tâche accueille les visiteurs, et chacun a la sienne pour envoyer sa demande et recevoir sa réponse : un visiteur lent
// ne fait donc attendre personne. La fonction du programme reste pourtant appelée par serve, pour une demande après l'autre :
// elle peut garder ce qu'elle veut dans ses variables.

// --- Répondre à un navigateur ---

private method sendResponse(link: Link, r: Response, isHead: bool) {
    var status = r.status;
    var body = r.body;
    var file = r.file;
    let headers = r.headers.copy();
    var size = gp_net_size(body);
    if (file != null) {
        size = gp_net_file_size(file);
        if (size < 0) {
            status = 404;
            body = "Introuvable";
            size = gp_net_size(body);
            file = null;
        }
    }
    let isEmpty = status is 204 or 304 || status < 200;
    if (!isEmpty && !hasHeader(headers, "content-type")) {
        headers["Content-Type"] = if (file != null) typeOfFile(file) else typeOfText(body);
    }
    for (let name, _ in headers.copy()) {
        match (name.toLower()) { "content-length", "connection", "transfer-encoding" => headers.remove(name); else => { } }
    }
    let length = if (isEmpty) "" else "Content-Length: ${size}\r\n";
    let head = "HTTP/1.1 ${status} ${reason(status)}\r\n${length}Connection: close\r\n${writeHeaders(headers)}\r\n";
    link.write(if (isEmpty || isHead || file != null) head else head + body);
    if (file != null && !isHead && !isEmpty) {
        gp_net_send_file(link.socket, file, size);
        link.check();
    }
}

// Lit une demande dont l'en-tête est arrivé ; null si elle est incorrecte.
private method(Request?) readRequest(link: Link) {
    let words = (link.line() ?? "").split(' ');
    if (words.length != 3 || !words[2].startsWith("HTTP/")) { return null; }
    let headers = readHeaders(link);
    var target = words[1];
    if (target.toLower().startsWith("http://")) { target = parseUrl(target).target; }
    if (!target.startsWith("/")) { return null; }
    let at = target.indexOf('?') ?? target.length;
    let path = gp_net_decode(target.substring(0, at), false);
    // /../secret : un programme qui envoie des fichiers en sortirait de son dossier
    if (path.split('/').contains("..")) { return null; }
    if ((headers["expect"] ?? "").toLower() == "100-continue") { link.write("HTTP/1.1 100 Continue\r\n\r\n"); }
    let size = bodySize(headers) ?? 0;
    if (size > LARGEST_BODY) { fail("texte trop long"); }
    gp_net_read_body(link.socket, size, null, LARGEST_BODY);
    link.check();
    let count = gp_net_body_size(link.socket, false);
    let raw = [0; max(count, 0)];
    if (count > 0) { gp_net_body_bytes(link.socket, raw); }
    let request = Request {
        verb: words[0].toUpper(), path: path, query: parseQuery(target.substring(min(at + 1, target.length))), headers: headers,
        body: gp_net_body(link.socket, false), host: gp_net_peer(link.socket)
    };
    return if (count > 0) request.gp_keep(raw) else request;
}

// Une demande, et le canal par lequel lui répondre. Si serve s'arrête sans l'avoir fait, le visiteur n'attend plus.
private class Visit {
    let request: Request;
    let reply: Channel<Response>;
    destructor() { reply.close(); }
}

// S'occupe d'un visiteur, dans sa propre tâche. Une panne avec lui ne concerne que lui.
private method answer(link: Link, visits: Channel<Visit>) {
    gp_net_timeout(link.socket, PATIENCE);
    var request: Request? = null;
    try {
        request = readRequest(link);
    } catch (e: NetworkError) {
        refuse(link, if (e.message == "texte trop long") 413 else 400);
        return;
    }
    if (request == null) { refuse(link, 400); return; }
    let visit = Visit { request: request, reply: Channel<Response>() };
    visits.send(visit);
    let response = visit.reply.receive();
    if (response == null) { return; }
    try {
        sendResponse(link, response, request.verb == "HEAD");
    } catch (e: NetworkError) { }
}

private method refuse(link: Link, status: int) {
    try {
        sendResponse(link, Response { status: status, body: reason(status) }, false);
        gp_net_finish(link.socket);
    } catch (e: NetworkError) { }
}

// Un visiteur connecté qui n'a pas encore fini de demander.
private struct Visitor {
    link: Link;
    since: double;
}

// Accueille les visiteurs. Un navigateur ouvre souvent des connexions d'avance, sans rien demander : elles n'ont une tâche
// qu'une fois leur demande arrivée.
private method welcome(server: Link, visits: Channel<Visit>) {
    var visitors: Visitor[] = [];
    while (true) {
        let sockets = [gp_net_fd(server.socket)];
        for (let v in visitors) { sockets.push(gp_net_fd(v.link.socket)); }
        gp_net_wait_any(sockets, sockets.length, if (visitors.length > 0) 5 else -1);
        stopHere();
        let left: Visitor[] = [];
        for (let i, v in visitors) {
            let state = if (sockets[i + 1] >= 0) gp_net_pull(v.link.socket) else 0;
            match (state) {
                0 => { if (clock() - v.since < PATIENCE) { left.push(v); } }
                1 => { let link = v.link; startInside(() => answer(link, visits)); }
                2 => { let link = v.link; startInside(() => refuse(link, 431)); }
                else => { }
            }
        }
        visitors = left;
        if (sockets[0] >= 0) {
            let link = Link { socket: gp_net_accept(server.socket) };
            if (gp_net_error(link.socket) == null) { visitors.push(Visitor { link: link, since: clock() }); } else { sleep(0.1); }
        }
        if (visitors.length > 500) { visitors.removeAt(0); }
    }
}

// Un serveur web : appelle cette fonction pour chaque demande, l'une après l'autre, sans jamais s'arrêter.
method serve(port: int, handler: (Request) => Response) { serve("", port, handler); }

// Un serveur web qui n'écoute que par une adresse : serve("localhost", 8080, ...) ne répond qu'aux programmes de cet ordinateur.
method serve(host: string, port: int, handler: (Request) => Response) {
    let server = Link { socket: gp_net_listen(host, port, false) };
    server.check();
    let visits = Channel<Visit>();
    let door = startInside(() => welcome(server, visits));
    try {
        for (let v in visits) {
            var response = Response { status: 500, body: "Erreur du serveur" };
            try {
                response = handler(v.request);
            } catch (e) {
                eprintln("erreur en répondant à ${v.request.verb} ${v.request.path} : ${e}");
            }
            v.reply.send(response);
        }
    } finally { // on arrête la tâche de ce serveur : son port est libre aussitôt
        gp_task_end(door.task);
        gp_channel_drop(visits.channel);
    }
}
