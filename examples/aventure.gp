// Un mini jeu d'aventure : enums avec données, match et saisie.
// Commandes : nord, sud, est, ouest, dire MESSAGE, fin.

enum Direction { Nord, Sud, Est, Ouest }

enum Commande {
    Aller(ou: Direction),
    Dire(message: string),
    Quitter,
    Inconnue(texte: string),
}

method(Commande) lire(ligne: string) {
    if (ligne.startsWith("dire ")) {
        return Commande.Dire(ligne.substring(5));
    }
    return match (ligne.trim()) {
        "nord", "n" => Commande.Aller(Direction.Nord);
        "sud", "s" => Commande.Aller(Direction.Sud);
        "est", "e" => Commande.Aller(Direction.Est);
        "ouest", "o" => Commande.Aller(Direction.Ouest);
        "fin" => Commande.Quitter;
        else => Commande.Inconnue(ligne);
    };
}

class Joueur {
    var x: int = 0;
    var y: int = 0;

    method avance(d: Direction) {
        match (d) {
            Nord => y--;
            Sud => y++;
            Est => x++;
            Ouest => x--;
        }
    }
}

method main() {
    let joueur = Joueur {};
    var ligne = readLine("> ");
    while (ligne != null) {
        match (lire(ligne)) {
            Aller(d) => {
                joueur.avance(d);
                println("Tu vas vers ${d}. Position : ${joueur.x}, ${joueur.y}");
            }
            Dire(message) => println("Tu dis : ${message}");
            Quitter => break;
            Inconnue(texte) => println("Je ne comprends pas « ${texte} »");
        }
        ligne = readLine("> ");
    }
    println("Au revoir !");
}
