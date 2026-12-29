// Les fautes autour de « check » et dans le corps d'un test.
import tests.voisin;
import tests.constante;

class Boite { let n: int = 0; method verifie() { check(n == 0); } } //! « check » ne sert que dans un test. Solution : écris « test "ce qu'il vérifie" { check(...); } ».

method aide(n: int) { check(n > 2); } //! « check » ne sert que dans un test. Solution : écris « test "ce qu'il vérifie" { check(...); } ».

let VRAI = check(true); //! Une constante ne peut pas appeler « check ». Pourquoi : elle est calculée avant de lancer le programme.

test "le nombre de conditions" {
    check(); //! « check » attend une seule condition, et tu n'en donnes pas. Solution : pour comparer deux valeurs, écris « check(a == b) ».
    check(1 == 1, "raison"); //! « check » attend une seule condition, et tu en donnes 2. Solution : pour comparer deux valeurs, écris « check(a == b) ».
    check(3); //! Pour la condition de « check », j'attendais un « bool », et tu donnes un « int ».
    check("a" == 3); //! « == » ne s'applique pas à un « string » et un « int ».
    let v = check(true); //! Cet appel ne renvoie aucune valeur.
    let f = check; //! « check » n'est pas une valeur. Solution : écris « check(condition) ».
    println(this); //! « this » n'existe que dans les méthodes d'un type.
}

test "les noms d'autres langages" {
    assertEqual(1, 2); //! Je ne connais pas la méthode « assertEqual ». Solution : dans un test, écris « check(a == b) ».
    expect(3); //! Je ne connais pas la méthode « expect ». Solution : dans un test, écris « check(a == b) ».
    return 3; //! Un test ne renvoie pas de valeur. Solution : pour vérifier une condition, écris « check(...) ».
}

test "null" {
    let ages = ["Zoé": 12];
    let a = ages["Zoé"];
    check(a != 12);
    println(a + 1); //! « + » ne marche pas avec null, et cette valeur de type « int? » peut l'être. Solution : teste-la d'abord avec « != null », ou donne une autre valeur avec « ?? ».
    if (VRAI) {
        check(a == 12);
        println(a + 1);
    }
    match (3) { 3 => check(a != null); else => { } }
    println(a + 1); //! « + » ne marche pas avec null, et cette valeur de type « int? » peut l'être. Solution : teste-la d'abord avec « != null », ou donne une autre valeur avec « ?? ».
    check(a == 12);
    println(a + 1);
    var b = ages["Zoé"];
    check(b != null && b > 3);
    println(b + 1);
    b = null;
    println(b + 1); //! « + » ne marche pas avec null, et cette valeur de type « int? » peut l'être. Solution : teste-la d'abord avec « != null », ou donne une autre valeur avec « ?? ».
    var c = ages["Zoé"];
    check(c == null);
    println(c + 1); //! « + » ne marche pas avec null, et cette valeur de type « int? » peut l'être. Solution : teste-la d'abord avec « != null », ou donne une autre valeur avec « ?? ».
}

test "null" { check(true); } //! Un autre test de ce fichier porte déjà ce nom.
