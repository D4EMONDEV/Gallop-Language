import imports.reglages;

let HAUTEUR = 3;
let SURFACE = HAUTEUR * LARGEUR;            // LARGEUR vient de reglages.gp, qui la calcule avec HAUTEUR
let TITRE = "Grille ${LARGEUR}x${HAUTEUR}" + '!';
let JOURS: string[3] = ["lundi", "mardi", "mercredi"];
let QUITTER = 'q';
let AIDE = '?';
private let CACHE = "à moi";                // reglages.gp a la sienne

// Tous les calculs, avec les mêmes résultats que pendant l'exécution.
let ENTIERS: int[8] = [7 / 2, -7 / 2, -7 % 3, 2 - 5 * 3, -(4 + 1), int(2.9), int(-2.9), int('A')];
let PLUS_PETIT = -9223372036854775807 - 1;
let DEBORDE = PLUS_PETIT - 1;
let RETOURNE = PLUS_PETIT / -1;
let TIERS = 1.0 / 3;
let TIERS_FLOAT: float = 1.0 / 3;
let MELANGE = HAUTEUR / 2.0 + TIERS_FLOAT;
let DIXIEME: float = 0.1;
let CENTIEME = DIXIEME * DIXIEME;
let GROS: float = 16777217;
let CARRE = float(HAUTEUR) * 1.5;
let ENTIER = 16777217;
let ENTIER_FLOAT: float = ENTIER;
let ENTIER_DOUBLE: double = ENTIER_FLOAT;
let INFINI = 1 / 0.0;
let RIEN = 0 / 0.0;
let ZERO_NEGATIF = -0.0;
let EGAL_A_RIEN = RIEN == RIEN;
let LOGIQUE: bool[10] = [HAUTEUR > 2 && !EGAL_A_RIEN, true && false, false || HAUTEUR <= 2, 'a' < 'b', "a" == "a",
    TITRE != "Grille", Saison.Ete == ETE, Saison.Hiver == ETE, HAUTEUR <= 3, RIEN <= RIEN];
let ZERO = 0;                                       // le second opérande n'est calculé que s'il compte
let PROTEGE = (ZERO == 0 || 6 / ZERO == 2) && !(ZERO != 0 && 6 % ZERO == 0);
let EVITE = if (HAUTEUR > 0) "calculé" else "${1 / (HAUTEUR - 3)}";
let LETTRE = char(int('a') + HAUTEUR);
let INITIALE = JOURS[HAUTEUR - 2][0];
let LONGUEURS = JOURS.length * 100 + "été".length;
let TEXTES = string(HAUTEUR) + string(TIERS_FLOAT) + "${true}${'é'}${ETE}" + string("s");
let ETE = Saison.Ete;
let VIDE = Forme.Vide;                              // les autres cas transportent des données
let FORMES: Forme[2] = [VIDE, Forme.Point];
let DAMIER: int[2][HAUTEUR] = [[0, 1, HAUTEUR], [HAUTEUR; HAUTEUR]];
let POIDS: double[HAUTEUR] = [1, 2.5, DIXIEME];
let COPIE = JOURS;
let CHOISI: string[3] = if (HAUTEUR == 3) JOURS else ["", "", ""];
let RANGEES = DAMIER.length;
let Automne = 3;                                    // dans un motif, le cas d'enum passe avant
let bas = 1;                                        // rien n'oblige à écrire en majuscules

enum Forme {
    Cercle(rayon: double), Vide, Point

    method(string) nom() { return match (this) { VIDE => "vide"; Point => "point"; Cercle(r) => "cercle ${r}"; }; }
}

struct Monde {
    cases: bool[HAUTEUR][LARGEUR] = [[false; LARGEUR]; HAUTEUR];
    nom: string = TITRE;
}

class Compteur {
    let HAUTEUR: int = 40 + bas;    // un champ du même nom passe avant la constante
    var total: int = SURFACE;
    method(int) lit() { return HAUTEUR; }
    method(int) TITRE() { return 5; }
    method(int) titre() { let f = TITRE; return TITRE() + f(); }
}

method(string) reponse(touche: char) {
    return match (touche) {
        QUITTER => "au revoir";
        AIDE, 'h' => "aide";
        else => "?";
    };
}

method(string) saison(s: Saison) {
    return match (s) { ETE => "chaud"; Hiver => "froid"; Printemps, Automne => "doux"; };
}

method(string) taille(n: int?) {
    match (n) {
        null => return "rien";
        SURFACE, bas => return "connue";
        -1 => return "moins un";
        else => return "autre ${n}";
    }
}

method(int) somme(t: int[HAUTEUR]) {
    var total = 0;
    for (let x in t) { total += x; }
    return total;
}

method(string[HAUTEUR]) semaine() { return JOURS; }

method main() {
    println("${TITRE} ${SURFACE} ${marge()} ${titreCache()} ${CACHE} ${bas}");
    println("${ENTIERS.map(x => "${x}").join(" ")}");
    println("${PLUS_PETIT} ${DEBORDE} ${RETOURNE}");
    println("${TIERS} ${TIERS_FLOAT} ${MELANGE} ${DIXIEME} ${CENTIEME} ${GROS} ${CARRE} ${ENTIER_DOUBLE}");
    println("${INFINI} ${-INFINI} ${RIEN} ${ZERO_NEGATIF} ${1 / ZERO_NEGATIF} ${-ZERO_NEGATIF} ${-(-TIERS)} ${EGAL_A_RIEN}");
    println("${LOGIQUE.map(x => "${x}").join(" ")} ${PROTEGE} ${EVITE}");
    println("${LETTRE} ${INITIALE} ${LONGUEURS} ${TEXTES} ${RANGEES}");
    println("${FORMES[0].nom()} ${FORMES[1].nom()} ${VIDE.nom()} ${Forme.Cercle(2).nom()}");
    println(reponse('q') + reponse('?') + reponse('h') + reponse('x'));
    println(SAISONS.map(s => saison(s)).join(" ") + " " + saison(ETE));
    println("${taille(null)} ${taille(18)} ${taille(1)} ${taille(-1)} ${taille(3)}");

    // Tailles de tableaux, dans l'ordre des indices.
    var m = Monde { };
    m.cases[HAUTEUR - 1][LARGEUR - 1] = true;
    println("${m.cases.length} ${m.cases[0].length} ${m.cases[2][5]} ${m.nom}");
    let a: int[2][HAUTEUR] = [[1, 2, 3], [4, 5, 6]];
    let b: (int[2])[HAUTEUR] = [[1, 2]; HAUTEUR];
    let c: int[HAUTEUR][2] = [[1, 2]; 3];
    let d: int[HAUTEUR][string] = ["a": [1, 2, 3]];
    let e: int[string][HAUTEUR] = [["a": 1], [], ["b": 2]];
    let f: int[Saison][HAUTEUR] = [[ETE: 1], [], [Saison.Hiver: 2]];
    let g: int[HAUTEUR][Saison] = [ETE: [1, 2, 3]];
    let h: string?[HAUTEUR][] = [["a", null, "b"]];
    println("${a.length}${a[0].length} ${b.length}${b[0].length} ${c.length}${c[0].length} ${d["a"]![2]} ${e[2]["b"]!}"
        + " ${f[0][ETE]!} ${g[Saison.Ete]![1]} ${h[0].length}");
    let zeros: int[3] = [0; -(ZERO - HAUTEUR)];
    println(zeros.map(x => "${x}").join(""));

    // Un tableau constant se lit partout, et se copie.
    for (let j in JOURS) { printf("${j} "); }
    for (let rangee in DAMIER) { for (let x in rangee) { printf("${x} "); } }
    println("");
    var copie = JOURS;
    copie[0] = "dimanche";
    copie.sort();
    println("${copie.join(",")} ${JOURS.join(",")} ${COPIE[2]} ${CHOISI[1]} ${semaine()[0]}");
    println("${somme(DAMIER[1])} ${JOURS.contains("mardi")} ${JOURS.indexOf("mercredi")!} ${POIDS[2]} ${TOUCHES[1]}");
    let extensible = JOURS.copy();
    extensible.push("jeudi");
    println("${extensible.length} ${JOURS.length}");
    var i = 0;
    while (i < JOURS.length) { printf(JOURS[i].substring(0, 2)); i++; }
    println("");
    let lit = () => JOURS[bas] + TITRE;             // une fonction n'a rien à garder
    println(lit());

    // Le nom le plus proche passe avant.
    let compteur = Compteur { };
    compteur.total += HAUTEUR;
    println("${compteur.lit()} ${compteur.total} ${compteur.titre()}");
    let HAUTEUR = HAUTEUR + 4;
    println("${HAUTEUR} ${[1, 2].map(TITRE => TITRE + HAUTEUR).length}");
    let ages: int[string] = [TITRE: 1, JOURS[0]: 2];
    println("${ages[TITRE]!} ${ages["lundi"]!}");
}
