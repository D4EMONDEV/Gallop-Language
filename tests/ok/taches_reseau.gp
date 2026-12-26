// Des tâches qui se servent du réseau, sur cet ordinateur seulement.
method(string) longue(c: char, n: int) { return "".alignLeft(n, c); }

// Une conversation : une tâche par connexion, et une autre qui répète à tous ce que chacun dit.
method discussion() {
    let serveur = listen("localhost", 0);
    let paroles = Channel<string>();
    let arrivees = Channel<Connection>();
    let accueil = start(() => {
        while (true) {
            let c = serveur.accept();
            arrivees.send(c);
            start(() => {
                let nom = c.readLine() ?? "?";
                paroles.send("${nom} arrive");
                while (true) {
                    let l = c.readLine();
                    if (l == null) { break; }
                    paroles.send("${nom} : ${l}");
                }
                paroles.send("${nom} part");
            });
        }
    });
    let zoe = connect("localhost", serveur.port);
    zoe.write("Zoé\n");
    println(paroles.receive()!);
    let max = connect("localhost", serveur.port);
    max.write("Max\nbonjour\n");
    println(paroles.receive()!);
    println(paroles.receive()!);
    let cotes = [arrivees.receive()!, arrivees.receive()!];
    // On écrit ici pendant qu'une autre tâche lit la même connexion.
    for (let c in cotes) { c.write("à tous\n"); }
    println("${zoe.readLine()!} ${max.readLine()!}");
    zoe.close();
    println(paroles.receive()!);
    max.write("au revoir\n");
    println(paroles.receive()!);
    // Fermée d'ici, la connexion ne donne plus rien à la tâche qui la lit.
    for (let c in cotes) { c.close(); }
    println(paroles.receive()!);
    accueil.cancel();
    try { accueil.wait(); } catch (e: TaskCancelled) { println("accueil arrêté"); }
}

// Ce qui attend le réseau s'arrête sur demande, ou quand on ferme ce qu'il attend.
method attentes() {
    let serveur = listen("localhost", 0);
    let c = connect("localhost", serveur.port);
    let autre = serveur.accept();
    let sourd = listen("localhost", 0);     // il ne répondra jamais
    let udp = openUdp();
    let port = udp.port;
    let muet = openUdp();
    let taches = [
        start(() => { serveur.accept(); }),
        start(() => { c.readLine(); }),
        start(() => { c.readAll(); }),
        start(() => { udp.receive(); }),
        start(() => { muet.receive(); }),
        start(() => { httpGet("http://localhost:${sourd.port}/"); }),
        start(() => { c.write(longue('x', 20000000)); }),
    ];
    sleep(0.1);
    println(taches.map(t => t.isDone()));
    let debut = clock();
    for (let t in taches) { t.cancel(); }
    for (let t in taches) { try { t.wait(); println("?"); } catch (e: TaskCancelled) { } }
    println("arrêtées ${clock() - debut < 30}");

    let lit = start(() => { try { serveur.accept(); } catch (e: NetworkError) { return e.message; } return "?"; });
    let ligne = start(() => autre.readLine() ?? "plus rien");
    let message = start(() => { try { udp.receive(); } catch (e: NetworkError) { return e.message; } return "?"; });
    sleep(0.05);
    autre.close();
    serveur.close();
    udp.close();
    println("${lit.wait()} / ${ligne.wait()} / ${message.wait()}");
    try { autre.readLine(); } catch (e: NetworkError) { println(e.message); }
    try { serveur.accept(); } catch (e: NetworkError) { println(e.message); }

    // Chacune a son propre délai.
    let presse = start(() => {
        muet.timeout = 0.05;
        try { muet.receive(); } catch (e: NetworkError) { return e.message; }
        return "?";
    });
    println("${presse.wait()} ${muet.timeout}");
    let recoit = start(() => muet.receive().text);
    let envoie = openUdp();
    envoie.send("localhost", muet.port, "coucou");
    println(recoit.wait());
    println(port > 0);
}

// Deux tâches qui écrivent dans la même connexion ne mélangent pas leurs textes, et plusieurs peuvent accueillir.
method melange() {
    let serveur = listen("localhost", 0);
    let c = connect("localhost", serveur.port);
    let recu = start(() => serveur.accept().readAll());
    let ecrit = ['a', 'b', 'c'].map(x => start(() => { for (let i in 1..2) { c.write(longue(x, 3000000)); } }));
    for (let t in ecrit) { t.wait(); }
    c.close();
    let texte = recu.wait();
    var changements = 0;
    for (let i in 0..<6) {
        let part = texte.substring(i * 3000000, (i + 1) * 3000000);
        if (part != longue(part[0], 3000000)) { changements++; }
    }
    println("${texte.length} ${changements}");

    // Plusieurs qui lisent la même connexion reçoivent chacune des lignes entières.
    let source = connect("localhost", serveur.port);
    let puits = serveur.accept();
    let lit = [1, 2, 3, 4].map(n => start(() => {
        let lues: string[] = [];
        while (true) {
            let l = puits.readLine();
            if (l == null) { return lues; }
            lues.push(l);
        }
    }));
    for (let i in 1..2000) { source.write("${i} ${longue('x', i % 50)}|\n"); }
    source.close();
    let toutes: int[] = [];
    for (let t in lit) {
        for (let l in t.wait()) {
            let mots = l.split(' ');
            let n = mots[0].toInt() ?? 0;
            if (mots.length == 2 && mots[1] == longue('x', n % 50) + "|") { toutes.push(n); }
        }
    }
    toutes.sort();
    println("${toutes.length} ${toutes.sum()}");

    let equipe = [1, 2, 3].map(i => start(() => {
        var n = 0;
        while (true) {
            let v = serveur.accept();
            let l = v.readLine() ?? "";
            if (l == "stop") { return n; }
            v.write(l.toUpper() + "\n");
            n++;
        }
    }));
    let reponses = "un deux trois quatre cinq six sept huit neuf dix".split(' ').parallelMap(m => {
        let v = connect("localhost", serveur.port);
        v.write(m + "\n");
        return v.readLine() ?? "?";
    });
    println(reponses);
    for (let i in 1..3) { connect("localhost", serveur.port).write("stop\n"); }
    println(equipe.map(t => t.wait()).sum());
}

// Un serveur web dans une tâche. Ses visiteurs sont servis ensemble, mais la fonction n'est appelée que pour un à la fois.
method web() {
    let place = listen("localhost", 0);
    let port = place.port;
    place.close();
    let site = start(() => {
        var visites = 0;
        serve("localhost", port, r => {
            visites++;
            if (r.path == "/total") { return Response { body: "${visites}" }; }
            return Response { body: r.path + r.body };
        });
    });
    while (true) {
        try { connect("localhost", port).close(); break; } catch (e: NetworkError) { sleep(0.01); }
    }
    var pages: string[] = [];
    for (let i in 1..60) { pages.push("/${i}"); }
    let lues = pages.parallelMap(p => httpPost("http://localhost:${port}${p}", "!").body);
    println(lues == pages.map(p => p + "!"));

    // Un visiteur lent, qui n'a envoyé que la moitié de sa demande.
    let lent = connect("localhost", port);
    lent.write("POST /lent HTTP/1.1\r\nContent-Length: 6\r\n\r\nabc");
    sleep(0.05);
    println(httpGet("http://localhost:${port}/total").body);
    lent.write("def");
    println(lent.readAll().endsWith("/lentabcdef"));

    site.cancel();
    try { site.wait(); } catch (e: TaskCancelled) { println("site fermé"); }
    println(site.isDone());
    try { connect("localhost", port); } catch (e: NetworkError) { println(e.message == "connexion refusée : localhost:${port}"); }
    println(listen("localhost", port).port == port);

    // Un site que l'on arrête alors que trois visiteurs attendent encore leur réponse : ils n'attendent plus.
    let bouche = start(() => serve("localhost", port, r => { sleep(60); return Response { }; }));
    let visiteurs = [1, 2, 3].map(n => start(() => {
        while (true) {
            try { return httpGet("http://localhost:${port}/${n}").status; } catch (e: NetworkError) {
                if (!e.message.startsWith("connexion refusée")) { return 0; }
                sleep(0.01);
            }
        }
    }));
    sleep(0.2);
    bouche.cancel();
    try { bouche.wait(); } catch (e: TaskCancelled) { }
    println(visiteurs.map(v => v.wait(20) ?? -1));
    for (let v in visiteurs) { v.cancel(); }
}

// Quatre tâches ferment la même connexion au même moment, pendant qu'une cinquième la lit : elle ne se ferme qu'une fois.
method fermetures() {
    let serveur = listen("localhost", 0);
    var restent = 0;
    for (let tour in 1..50) {
        let ici = connect("localhost", serveur.port);
        let autre = serveur.accept();
        let pret = Channel<bool>();
        let lecteur = start(() => ici.readLine());
        let taches = [1, 2, 3, 4].map(n => start(() => { pret.receive(); ici.close(); }));
        pret.close();
        for (let t in taches) { t.wait(); }
        if (lecteur.wait() != null) { restent++; }
    }
    println(restent);
}

// Une connexion que l'on ferme pendant qu'une tâche y lit une ligne sans fin : le début reçu n'est pas une ligne, ni ce que l'autre avait à dire.
method coupures() {
    let serveur = listen("localhost", 0);
    let bout = longue('x', 100000);
    var lignes = 0;
    var textes = 0;
    let refus: string[] = [];
    for (let essai in 1..20) {
        let c = connect("localhost", serveur.port);
        let autre = serveur.accept();
        let envoi = start(() => { try { while (true) { c.write(bout); } } catch (e: NetworkError) { return e.message; } });
        let ligne = start(() => autre.readLine());
        let tout = start(() => { sleep(0.004); return autre.readAll(); });
        sleep(0.008);
        if (essai % 2 == 0) { autre.close(); } else { c.close(); sleep(0.001); autre.close(); }
        if (ligne.wait() != null && essai % 2 == 0) { lignes++; }
        if (tout.wait() != "" && essai % 2 == 0) { textes++; }
        let dit = envoi.wait();
        if (essai % 2 != 0 && !refus.contains(dit)) { refus.push(dit); }
    }
    println("${lignes} lignes, ${textes} textes, ${refus}");
}

method main() {
    discussion();
    coupures();
    attentes();
    melange();
    web();
    fermetures();
}
