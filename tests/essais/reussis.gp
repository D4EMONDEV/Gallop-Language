// Des vérifications vraies, sur toutes sortes de valeurs. Rien d'autre que le nom des tests ne s'affiche.
class Compte {
    static var total: int = 0;
    static var noms: string[] = [];
    let nom: string;
    var solde: int = 0;
    constructor(nom: string) { this.nom = nom; total++; noms.push(nom); }
    method(string) toString() { return "Compte de ${nom}"; }
}

struct Point { x: int; y: int = 0; }
enum Forme { Rond(rayon: double), Vide }

method(Compte?) cherche(nom: string) { return if (nom == "") null else Compte(nom); }
method(int) suivant() { Compte.total++; return Compte.total; }

// « test » et « check » restent des noms comme les autres.
class Essai {
    let test: int = 3;
    method(int) check() { return test; }
}
method(int) test(test: int) { return test; }

test "calcule" {
    check(1 + 1 == 2);
    check(2 < 3 && 3 >= 3);
    check(0.5 * 4 == 2);
    check('a' < 'b');
    check("été".length == 3);
}

test "un premier compte" {
    let c = Compte("Zoé");
    check(Compte.total == 1);
    check(Compte.noms.join(",") == "Zoé");
    check(c == c);
    check("${c}" == "Compte de Zoé");
}

test "un autre compte : le test repart de zéro" {
    check(Compte.total == 0);
    check(Compte.noms.length == 0);
    Compte("Max");
    check(Compte.total == 1);
}

test "chaque valeur n'est calculée qu'une fois" {
    check(suivant() == 1);
    check(3 > suivant());
    check(suivant() == 3 || suivant() == 0);
    check(Compte.total == 3);
}

test "une valeur vérifiée n'est plus null" {
    let c = cherche("Zoé");
    check(c != null);
    check(c.nom == "Zoé");
    check(cherche("") == null);
    var n: int? = "12".toInt();
    check(null != n);
    check(n + 1 == 13);
    let ages = ["Zoé": 12];
    check(ages["Zoé"]! == 12);
    check(ages["Max"] == null);
}

test "struct, enum, tableau et date" {
    check(Point { x: 1 } == Point { x: 1, y: 0 });
    check(Forme.Rond(1.5) != Forme.Vide);
    let t: int[3] = [1, 2, 3];
    check(t == [1, 2, 3]);
    check(date(2026, 12, 24) < date(2026, 12, 25));
    check(date(2026, 12, 24).addDays(1) == date(2026, 12, 25));
}

test "dans une boucle, un match ou une fonction" {
    for (let i in 1..3) { check(i < 4); }
    match (Forme.Vide) { Vide => check(true); else => check(false); }
    let doubles = [1, 2].map(n => {
        check(n > 0);
        return n * 2;
    });
    check(doubles[1] == 4);
    check(Essai { }.check() == test(3));
}

test "s'arrête avant la fin" {
    if (Compte.total == 0) { return; }
    check(false);
}

test "vide" { }

test "un nom avec \"guillemets\", 100 %s, \\ et été" { check(true); }

method main() { println("jamais affiché"); }
