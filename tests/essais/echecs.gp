// Ce qui s'affiche quand une vérification est fausse, ou quand le programme s'arrête : les autres tests continuent.
import echecs.joueur;
import echecs.muet;

class Compte {
    let nom: string;
    method(string) toString() { return "Compte de ${nom}"; }
}
class Boite { let n: int = 0; }
struct Point { x: int; nom: string?; private secret: int = 0; }
enum Sens { Nord, Sud }
enum Forme { Rond(rayon: double), Vide }

method(int) aire(l: int, h: int) { return l * h; }
method sansFin(n: int) {
    sansFin(n + 1);
    println(n);
}

test "un nombre" { check(aire(3, 4) == 13); }
test "un nombre et un décimal" { let n = 3; check(n > 3.5); }
test "un décimal" { check(0.1 + 0.2 == 0.3); }
test "un texte" { let nom = "Zoé"; check(nom + "\n" == "\"Max\""); }
test "un caractère" { check("été"[0] != 'é'); }
test "un booléen" { let ok = false; check(ok == true); }
test "un enum" { check(Sens.Nord == Sens.Sud); }
test "un enum avec données" { check(Forme.Rond(1.5) == Forme.Vide); }
test "une struct" { check(Point { x: 1 } == Point { x: 1, nom: "a" }); }
test "un tableau de taille fixe" { let t: string[2] = ["a", "b"]; check(t == ["a", "c"]); }
test "une date" { check(date(2026, 12, 25) <= date(2026, 12, 24, 20, 30)); }
test "un objet qui a un texte" { check(Compte { nom: "a" } == Compte { nom: "b" }); }
test "un objet sans texte" { let b = Boite { }; check(b != b); }

test "null" { let d = ["Zoé": 12]; check(d["Max"] != null); }
test "pas null" { let d = ["Zoé": 12]; check(null == d["Zoé"]); }
test "une condition sans comparaison" { check("Zoé".startsWith("M") || !true); }
test "une seule condition" { let ok = false; check(ok); }

test "sur plusieurs lignes" {
    check(aire(3, 4)
        >
        13);
}

test "la première des deux" {
    println("une ligne");
    printf("un début");
    check(1 > 2);
    println("jamais affiché");
    check(3 > 4);
}

test "au deuxième tour, dans une fonction" {
    let _ = [1, 2, 3].map(x => {
        check(x < 2);
        return x;
    });
}

test "une erreur d'exécution" { let t = [1]; check(t[1] == 1); }
test "une valeur null" { let d = ["Zoé": 12]; check(d["Max"]! == 12); }
test "une récursion sans fin" { sansFin(0); }
test "un arrêt brutal" { runProgram("sh", ["-c", "kill -TERM $PPID"]); }
test "arrêté par le système" { runProgram("sh", ["-c", "kill -KILL $PPID"]); }
test "une ligne finie" { println("une ligne"); printf(""); }
test "et celui-ci réussit" { printf("un début\n"); eprintln("une erreur"); printf("sans fin de ligne"); }
