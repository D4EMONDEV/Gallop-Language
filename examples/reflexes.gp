// Un jeu de réflexes : appuyer sur Entrée dès que le signal apparaît. Montre les pauses, les durées et l'heure.

let MANCHES = 3;

method(string) salut(t: DateTime) {
    return match (t.hour) { 5..17 => "Bonjour"; 18..22 => "Bonsoir"; else => "Encore debout"; };
}

method(string) avis(secondes: double) {
    if (secondes < 0.05) { return "trop tôt, tu as deviné !"; }
    if (secondes < 0.25) { return "excellent"; }
    return if (secondes < 0.4) "bien" else "peut mieux faire";
}

method main() {
    let debut = now();
    println("${salut(debut)} ! Il est ${debut.hour} h ${debut.minute}.");
    println("Appuie sur Entrée dès que tu vois « Maintenant ».");

    let temps: double[] = [];
    for (let manche in 1..MANCHES) {
        printf("Manche ${manche} : prêt... ");
        sleep(1 + random() * 2);                // entre une et trois secondes
        printf("Maintenant ! ");
        let signal = clock();
        if (readLine() == null) {               // plus rien à lire
            println();
            break;
        }
        let duree = clock() - signal;
        temps.push(duree);
        println("  ${round(duree * 1000)} millièmes de seconde : ${avis(duree)}");
    }

    let meilleur = temps.min();
    if (meilleur == null) { return; }           // aucune manche jouée
    println("En moyenne : ${round(temps.sum() / temps.length * 1000)} millièmes.");
    println("Ton meilleur temps : ${round(meilleur * 1000)} millièmes, le ${debut.day}/${debut.month}/${debut.year}.");
}
