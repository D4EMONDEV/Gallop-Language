// Un paquet : « gallop test » dans ce dossier lance ses tests, et examples/vingt-et-un s'en sert.
enum Couleur {
    Trèfle, Carreau, Cœur, Pique

    method(char) signe() { return match (this) { Trèfle => '♣'; Carreau => '♦'; Cœur => '♥'; Pique => '♠'; }; }
}

struct Carte {
    rang: int;              // de 1, l'as, à 13, le roi
    couleur: Couleur;

    method(string) toString() {
        let nom = match (rang) { 1 => "A"; 11 => "V"; 12 => "D"; 13 => "R"; else => "${rang}"; };
        return "${nom}${couleur.signe()}";
    }
}

// Les 52 cartes, dans l'ordre.
method(Carte[]) jeuComplet() {
    let cartes: Carte[] = [];
    for (let couleur in [Couleur.Trèfle, Couleur.Carreau, Couleur.Cœur, Couleur.Pique]) {
        for (let rang in 1..13) { cartes.push(Carte { rang: rang, couleur: couleur }); }
    }
    return cartes;
}

test "le jeu a 52 cartes différentes" {
    let vues: bool[Carte] = [];
    for (let carte in jeuComplet()) { vues[carte] = true; }
    check(vues.length == 52);
}

test "une carte s'affiche en deux signes" {
    check("${Carte { rang: 1, couleur: Couleur.Pique }}" == "A♠");
    check("${Carte { rang: 10, couleur: Couleur.Cœur }}" == "10♥");
}
