// Un projet : dans ce dossier, « gallop run » lance le jeu et « gallop test » ses tests. « gallop run 7 » rejoue toujours la même partie.
import cartes;
import main_du_joueur;

method main(args: string[]) {
    let graine = if (args.length > 0) args[0].toInt() else null;
    if (graine != null) { seedRandom(graine); }

    let pioche = jeuComplet();
    pioche.shuffle();
    let joueur = Main { };
    let banque = Main { };
    for (let i in 1..2) {
        joueur.prend(pioche.pop());
        banque.prend(pioche.pop());
    }

    println("La banque montre ${banque.cartes[0]}.");
    while (joueur.points() < 21) {
        printf("Vous avez ${joueur}. Une carte de plus ? (o/n) ");
        let réponse = readLine();
        if (réponse == null || réponse != "o") { break; }
        joueur.prend(pioche.pop());
    }
    println("\nVous terminez avec ${joueur}.");
    if (joueur.points() > 21) { println("C'est trop : perdu !"); return; }
    while (banque.points() < 17) { banque.prend(pioche.pop()); }
    println("La banque termine avec ${banque}.");

    let écart = joueur.points() - (if (banque.points() > 21) 0 else banque.points());
    println(if (écart > 0) "Gagné !" else if (écart == 0) "Égalité." else "Perdu !");
}
