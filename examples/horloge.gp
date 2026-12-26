// Une horloge à aiguilles, dessinée en texte : à l'heure de l'ordinateur, ou à l'heure demandée (horloge.gp 10 9).
// Montre les fonctions de calcul : sin, cos, PI, round, abs et min.

let RAYON = 10;
let LIGNES = 2 * RAYON + 1;
let COLONNES = 4 * RAYON + 2;       // une lettre est à peu près deux fois plus haute que large

class Cadran {
    var cases: char[LIGNES][COLONNES] = [[' '; COLONNES]; LIGNES];

    // `tour` : 0.0 pour midi, 0.25 pour 3 heures, 0.5 pour 6 heures...
    method pose(tour: double, distance: double, texte: string) {
        let angle = tour * 2 * PI;
        let ligne = RAYON - round(distance * cos(angle));
        let colonne = 2 * RAYON + round(2 * distance * sin(angle));
        for (let i, c in texte) { cases[ligne][colonne + i] = c; }
    }

    method aiguille(tour: double, longueur: double, signe: string) {
        for (let i in 1..round(2 * longueur)) { pose(tour, i / 2.0, signe); }
    }

    method(string) toString() { return cases.map(ligne => ligne.map(c => string(c)).join("")).join("\n"); }
}

method main(args: string[]) {
    let maintenant = now();
    let heure = if (args.length > 0) args[0].toInt() ?? 0 else maintenant.hour;
    let minute = if (args.length > 1) args[1].toInt() ?? 0 else maintenant.minute;
    if (heure < 0 || heure > 23 || minute < 0 || minute > 59) {
        println("Cette heure n'existe pas.");
        return;
    }

    let grande = minute / 60.0;
    let petite = (heure % 12 + grande) / 12;

    let cadran = Cadran { };
    for (let i in 1..60) { cadran.pose(i / 60.0, RAYON, "."); }
    for (let h in 1..12) { cadran.pose(h / 12.0, RAYON - 1, "${h}"); }
    cadran.aiguille(grande, 7.5, "*");
    cadran.aiguille(petite, 4.5, "#");
    cadran.pose(0, 0, "o");
    println(cadran);

    let ecart = abs(grande - petite) * 360;
    println("Les aiguilles forment un angle de ${round(min(ecart, 360 - ecart))} degrés.");
}
