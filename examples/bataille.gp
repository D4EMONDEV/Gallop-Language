// Le jeu de la bataille. Montre l'affichage : une struct, un tableau et un dictionnaire s'affichent comme on les écrit
// dans le code, et « toString » choisit un autre texte. Et le hasard : « shuffle » mélange le paquet.

enum Couleur {
    Pique, Coeur, Carreau, Trefle

    method(string) toString() { return match (this) { Pique => "♠"; Coeur => "♥"; Carreau => "♦"; Trefle => "♣"; }; }
}

struct Carte {
    force: int;             // de 7 à 14, l'as
    couleur: Couleur;

    // Une carte s'affiche « 10♥ » ou « roi♠ », et non « Carte { force: 10, couleur: ♥ } ».
    method(string) toString() {
        let nom = match (force) { 11 => "valet"; 12 => "dame"; 13 => "roi"; 14 => "as"; else => "${force}"; };
        return "${nom}${couleur}";
    }
}

// Sans « toString », les champs s'affichent avec leur nom.
struct Tour {
    numero: int;
    cartes: Carte[string];
    gagnant: string?;       // null s'il y a égalité
}

method main(args: string[]) {
    let paquet: Carte[] = [];
    for (let couleur in [Couleur.Pique, Couleur.Coeur, Couleur.Carreau, Couleur.Trefle]) {
        for (let force in 7..14) { paquet.push(Carte { force: force, couleur: couleur }); }
    }
    if (args.length > 0 && let partie = args[0].toInt()) { seedRandom(partie); }    // le même numéro redonne la même partie
    paquet.shuffle();

    let zoe = paquet.slice(0, 6);
    let luc = paquet.slice(6, 12);
    println("Zoé : ${zoe}");
    println("Luc : ${luc}");

    let points = ["Zoé": 0, "Luc": 0];
    for (let i, z in zoe) {
        let l = luc[i];
        let gagnant = if (z.force == l.force) null else if (z.force > l.force) "Zoé" else "Luc";
        if (gagnant != null) { points[gagnant] = (points[gagnant] ?? 0) + 1; }
        println(Tour { numero: i + 1, cartes: ["Zoé": z, "Luc": l], gagnant: gagnant });
    }
    println("Points : ${points}");
}
