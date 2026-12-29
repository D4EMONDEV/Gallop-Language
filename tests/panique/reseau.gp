//! reseau.gp:7:5 Personne n'attrape cette erreur : NetworkError { message: "connexion refusée : localhost:1" }
// Une panne que rien n'attrape montre la ligne du programme, et non celle de la bibliothèque.
method essaie(port: int) {
    try { httpGet("http://localhost:1/"); } catch (e: NetworkError) { println(e.message); }
    let ami = listen("localhost", 0);
    println(ami.port > 0);
    connect("localhost", port);
}

method main() { essaie(1); }
