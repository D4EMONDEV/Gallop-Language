// Des connexions et des messages, sans quitter l'ordinateur. Le web se vérifie dans tests/reseau.py.
class Joueur {
    let connexion: Connection;
    let nom: string;

    constructor(connexion: Connection) {
        this.connexion = connexion;
        connexion.write("nom ?\n");
        nom = connexion.readLine() ?? "inconnu";
    }

    destructor() { println("au revoir ${nom}"); }
}

method(string) essaie(action: () => void) {
    try { action(); } catch (e: NetworkError) { return e.message; }
    return "réussi";
}

method(Connection) appelle(s: Server) { return connect("localhost", s.port); }

method connexions() {
    let serveur = listen("localhost", 0);
    let client = appelle(serveur);
    client.write("Zoé\nune ligne\r\n\nabcé");
    let j = Joueur(serveur.accept());
    println("${j.nom} depuis ${j.connexion.host}, ${client.port == serveur.port}");
    println("[${client.readLine() ?? "?"}]");
    println("[${j.connexion.readLine() ?? "?"}] [${j.connexion.readLine() ?? "?"}]");
    println("[${j.connexion.readInput(3) ?? "?"}] [${j.connexion.readInput(0) ?? "?"}]");
    client.write("fin");
    client.close();
    client.close();
    println("[${j.connexion.readInput(100) ?? "null"}] [${j.connexion.readLine() ?? "null"}] [${j.connexion.readLine() ?? "null"}] [${j.connexion.readAll()}]");
    println(essaie(() => client.write("x")));
    println(essaie(() => { client.readLine(); }));

    // Un gros texte, plus grand que ce que le système garde en attente.
    let autre = appelle(serveur);
    let recu = serveur.accept();
    let bloc = "é".alignLeft(1000, '-') + "\n";
    var total = 0;
    for (let tour in 1..300) {
        recu.write(bloc);
        total += (autre.readLine() ?? "").length;
    }
    println(total);
    recu.close();
    println("[${autre.readAll()}]");

    serveur.timeout = 0.01;
    println(essaie(() => { serveur.accept(); }));
    serveur.close();
    println(essaie(() => { serveur.accept(); }));
    println(essaie(() => { appelle(serveur); }).startsWith("connexion refusée : localhost:"));
}

method attente() {
    let serveur = listen(0);
    let client = appelle(serveur);
    client.timeout = 0.02;
    let debut = clock();
    println("${essaie(() => { client.readLine(); })} ${clock() - debut >= 0.02}");
    client.timeout = 0;
    let ami = serveur.accept();
    ami.write("a\0b\n");
    println((client.readLine() ?? "?").length);
    for (let nom in ["", "localhost", "127.0.0.1"]) { println(essaie(() => { listen(nom, serveur.port); }).startsWith("le port ${serveur.port} est déjà utilisé")); }
    println(essaie(() => { listen("192.0.2.1", 0); }));
    println(essaie(() => { connect("localhost", -1); }));
    println(essaie(() => { connect("", 80); }) == "réussi");
}

method messages() {
    let a = openUdp();
    let b = openUdp();
    for (let texte in ["bonjour", "", "deux\nlignes é"]) { a.send("localhost", b.port, texte); }
    for (let i in 1..3) {
        let m = b.receive();
        println("${m.text.length} [${m.text}] ${m.host} ${m.port == a.port}");
        b.send(m.host, m.port, "reçu ${i}");
    }
    println("${a.receive().text} ${a.receive() == UdpMessage { text: "reçu 2", host: "127.0.0.1", port: b.port }}");
    println(essaie(() => a.send("localhost", b.port, "x".alignLeft(70000))));
    a.receive();
    a.timeout = 0.01;
    println(essaie(() => { a.receive(); }));
    a.close();
    println(essaie(() => a.send("localhost", 9, "x")));
}

method main() {
    connexions();
    attente();
    messages();
    println(urlEncode("a b/é?&=+~_-."));
    let r = Request { path: "/x", body: "a=1&b=%C3%A9+%2B&c&=vide&a=2" };
    println("${r.verb} ${r.form()} ${Response { }}");
    println(essaie(() => { httpGet("rien"); }));
}
