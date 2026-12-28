// Ce que tests/reseau.py demande à Gallop : client.gp commande url...
method montre(r: Response) {
    println(r.status);
    let names: string[] = [];
    for (let name, _ in r.headers) { names.push(name); }
    names.sort();
    for (let name in names) { println("${name}: ${r.headers[name]!}"); }
    println("");
    printf(r.body);
}

method essaie(args: string[]) {
    match (args[0]) {
        "get" => montre(httpGet(args[1]));
        "post" => montre(httpPost(args[1], args[2]));
        "envoie" => montre(httpPost(args[1], readFile(args[2])!));
        "request" => {
            let headers: string[string] = [];
            for (let i in 4..<args.length by 2) { headers[args[i]] = args[i + 1]; }
            montre(httpRequest(args[1], args[2], args[3], headers));
        }
        "envoie-octets" => montre(httpRequest(args[1], args[2], readBytes(args[3])!, []));
        "octets" => {
            let r = httpGet(args[1]);
            println("${writeBytes(args[2], r.bytes())} ${r.bytes() == r.bytes()} ${r.body.toBytes() == r.bytes()}");
        }
        "download" => { download(args[1], args[2]); println("rangé"); }
        "longueurs" => { let r = httpGet(args[1]); println("${r.body.length} ${r.body.split("\n").length}"); }
        "brut" => {     // envoie ce texte à un port, et montre la réponse
            let c = connect("localhost", args[1].toInt()!);
            c.timeout = 5;
            c.write(args[2]);
            printf(c.readAll());
        }
        else => println("commande inconnue");
    }
}

method main(args: string[]) {
    try { essaie(args); } catch (e: NetworkError) { println("panne : ${e.message}"); }
}
