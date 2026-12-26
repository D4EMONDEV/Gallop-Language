// Un tableau constant dont le type n'est pas écrit : ses valeurs sont comptées.
enum Sens { Nord, Sud, Est }

let N = 3;
let MOIS = ["janvier", "février", "mars"];
let PRIX = [1.5, 2, 3];
let ENTIERS_PUIS_DECIMAL = [1, 2.5];
let CASES = [[1, 2], [3, 4], [5, 6]];
let MELANGE = [[1, 2], [3.5, 4]];
let CUBE = [[[1], [2]], [[3], [4]]];
let ZEROS = [0; N * 2];
let GRILLE = [[false; 4]; N];
let LIGNES = [[0; 2], [7, 8]];
let SENS = [Sens.Nord, Sens.Est];
let LETTRES = ['a', 'é'];
let PREMIERES = [CASES[0], CASES[1]];
let DOUBLE = [CASES, CASES];
let CHOIX = if (N > 2) [1, 2] else [3, 4];
let TEXTES = ["${N} mois", "a" + "b", MOIS[1]];
let COPIE = MOIS;
let ECRIT: float[2] = [1, 2];
let UN = [42];

class Semaine {
    static let JOURS = ["lundi", "mardi"];
    static let NOTES = [[1, 2], [3, 4]];
    static var vus: string[] = ["lundi"];
}

struct Ligne { cases: int[N] = [0; N]; }

test "les tests les voient aussi" { check(MOIS.length == 3); }

method(int) somme(t: int[2]) { return t[0] + t[1]; }
method(string) typeDe(t: double[3]) { return "double[3]"; }
method(string) typeDe(t: double[2]) { return "double[2]"; }
method(string) typeDe(t: double[2][2]) { return "double[2][2]"; }
method(string) typeDe(t: int[2][2][1]) { return "int[2][2][1]"; }
method(string) typeDe(t: string[3]) { return "string[3]"; }

method main() {
    println("${MOIS} ${PRIX} ${ENTIERS_PUIS_DECIMAL}");
    println("${CASES} ${MELANGE} ${CUBE}");
    println("${ZEROS} ${GRILLE} ${LIGNES}");
    println("${SENS} ${LETTRES} ${PREMIERES} ${DOUBLE}");
    println("${CHOIX} ${TEXTES} ${COPIE} ${ECRIT} ${UN}");
    println("${typeDe(PRIX)} ${typeDe(ENTIERS_PUIS_DECIMAL)} ${typeDe(MELANGE)} ${typeDe(CUBE)} ${typeDe(TEXTES)}");
    println("${Semaine.JOURS} ${Semaine.NOTES[1][0]} ${Semaine.vus}");
    println("${MOIS.length} ${CASES[2][1]} ${somme(CASES[1])} ${MOIS.indexOf("mars") ?? -1} ${MOIS.contains("avril")}");
    for (let i, m in MOIS) { println("${i + 1}. ${m}"); }
    var copie = MOIS;
    copie[0] = "autre";
    let long = MOIS.copy();
    long.push("avril");
    println("${copie} ${MOIS[0]} ${long.length} ${MOIS == copie} ${(MOIS + ["avril"]).length}");
    println(Ligne { });
}
