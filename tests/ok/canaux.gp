// Des tâches qui se parlent.
class Mot { let texte: string; var fois: int = 1; destructor() { if (texte == "fin") { println("- fin"); } } }

enum Ordre { Ajoute(n: int), Montre, Stop }

method(string[]) lignes(n: int) {
    let t: string[] = [];
    for (let i in 1..n) { t.push("ligne ${i}"); }
    return t;
}

method main() {
    let canal = Channel<string>();
    start(() => {
        for (let l in lignes(3)) { canal.send(l); }
        canal.close();
    });
    for (let l in canal) { println(l); }
    println(canal.receive() ?? "fermé");
    println(canal.send("trop tard"));

    // Un canal limité fait attendre celui qui envoie.
    let etroit = Channel<int>(2);
    let envoi = start(() => {
        for (let i in 1..5) { etroit.send(i); }
        etroit.close();
        return etroit.send(6);
    });
    var somme = 0;
    for (let i in etroit) {
        if (i == 2) { continue; }
        somme += i;
        if (i == 4) { break; }
    }
    println(somme);
    println(etroit.receive(60) ?? -1);
    println(envoi.wait());
    println(etroit.receive(0.01) ?? -1);

    // Le fermer libère celle qui attend pour envoyer. Il garde toujours au moins un message.
    let ferme = Channel<int>(0);
    let bloquee = start(() => "${ferme.send(1)} ${ferme.send(2)}");
    sleep(0.05);
    println(bloquee.isDone());
    ferme.close();
    println("${bloquee.wait()} ${ferme.receive()!} ${ferme.receive() ?? -1}");

    // Un canal s'agrandit sans mélanger ses messages, même quand on en a déjà lu.
    let file = Channel<int>();
    let lus: int[] = [];
    for (let tour in 0..3) {
        for (let i in 1..13) { file.send(tour * 13 + i); }
        for (let i in 1..5) { lus.push(file.receive()!); }
    }
    file.close();
    for (let m in file) { lus.push(m); }
    println(lus.length);
    var ordre = true;
    for (let i, m in lus) { ordre = ordre && m == i + 1; }
    println(ordre);

    // Un message peut être null : la boucle ne s'y trompe pas.
    let trous = Channel<int?>();
    trous.send(null);
    trous.send(4);
    trous.close();
    for (let q in trous) { println(q ?? -7); }

    // Un délai sans message.
    let calme = Channel<int>();
    println(calme.receive(0.01) ?? -2);
    println(calme.receive(0) ?? -3);

    // Chaque message n'arrive qu'une fois, dans l'ordre où une même tâche les a envoyés.
    let travaux = Channel<int>();
    let resultats = Channel<int[2]>();
    let equipe = lignes(4).map(l => start(() => { for (let n in travaux) { resultats.send([n, n * n]); } }));
    for (let i in 1..200) { travaux.send(i); }
    travaux.close();
    for (let t in equipe) { t.wait(); }
    resultats.close();
    var recus: int[] = [];
    var carres = 0;
    for (let r in resultats) { recus.push(r[0]); carres += r[1]; }
    recus.sort();
    println("${recus.length} ${recus[0]} ${recus[199]} ${carres}");

    // Un message est une copie.
    let mots = Channel<Mot>();
    let mot = Mot { texte: "un" };
    mots.send(mot);
    mot.fois = 9;
    println("${mots.receive()!.fois} ${mot.fois}");
    mots.send(Mot { texte: "fin" });
    println(mots.receive()!.texte);
    mots.send(Mot { texte: "fin" });    // jamais reçu : il disparaît avec le canal

    // Une tâche qui obéit, et répond par le canal reçu dans le message.
    let ordres = Channel<Ordre>();
    let reponses = Channel<string>();
    start(() => {
        var total = 0;
        for (let o in ordres) {
            match (o) {
                Ajoute(n) => { total += n; }
                Montre => { reponses.send("total : ${total}"); }
                Stop => { reponses.close(); return; }
            }
        }
    });
    ordres.send(Ordre.Ajoute(5));
    ordres.send(Ordre.Ajoute(7));
    ordres.send(Ordre.Montre);
    println(reponses.receive() ?? "?");
    ordres.send(Ordre.Stop);
    println(reponses.receive() ?? "plus rien");

    let retour = Channel<Channel<int>>();
    start(() => { retour.receive()!.send(42); });
    let ici = Channel<int>();
    retour.send(ici);
    println(ici.receive()!);

    // La valeur parcourue n'est évaluée qu'une fois, et la boucle s'imbrique.
    let deux = [Channel<int>(), Channel<int>()];
    for (let i, c in deux) { c.send(i); c.send(i + 10); c.close(); }
    for (let c in deux) { for (let v in c) { printf("${v} "); } }
    println("");
}
