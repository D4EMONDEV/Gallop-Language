// Les fautes autour de « check » et dans le corps d'un test.
import tests.voisin;
import tests.constante;

class Boite { let n: int = 0; method verifie() { check(n == 0); } } //! « check » ne sert que dans un test : test "ce qu'il vérifie" { check(...); }

method aide(n: int) { check(n > 2); } //! « check » ne sert que dans un test

let VRAI = check(true); //! une constante est calculée avant de lancer le programme

test "le nombre de conditions" {
    check(); //! « check » attend une seule condition, 0 reçue ; pour comparer deux valeurs : check(a == b)
    check(1 == 1, "raison"); //! « check » attend une seule condition, 2 reçues
    check(3); //! condition de « check » : « bool » attendu, « int » reçu
    check("a" == 3); //! « == » ne s'applique pas à « string » et « int »
    let v = check(true); //! cet appel ne renvoie aucune valeur
    let f = check; //! « check » n'est pas une valeur ; écrivez check(condition)
    println(this); //! « this » n'existe que dans les méthodes d'un type
}

test "les noms d'autres langages" {
    assertEqual(1, 2); //! méthode inconnue « assertEqual » ; dans un test, écrivez check(a == b)
    expect(3); //! méthode inconnue « expect » ; dans un test, écrivez check(a == b)
    return 3; //! un test ne renvoie pas de valeur ; pour vérifier une condition, écrivez check(...)
}

test "null" {
    let ages = ["Zoé": 12];
    let a = ages["Zoé"];
    check(a != 12);
    println(a + 1); //! peut être null
    if (VRAI) {
        check(a == 12);
        println(a + 1);
    }
    match (3) { 3 => check(a != null); else => { } }
    println(a + 1); //! peut être null
    check(a == 12);
    println(a + 1);
    var b = ages["Zoé"];
    check(b != null && b > 3);
    println(b + 1);
    b = null;
    println(b + 1); //! peut être null
    var c = ages["Zoé"];
    check(c == null);
    println(c + 1); //! peut être null
}

test "null" { check(true); } //! un autre test de ce fichier porte déjà ce nom
