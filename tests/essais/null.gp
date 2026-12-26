// Ce que montre un test quand une valeur peut être null.
struct Point { x: int; }
class Objet { var nom: string = "a"; var ami: Objet? = null; let liste: int[] = [1]; }

method(T?) id<T>(x: T?) { return x; }

test "réussi" {
    let age = ["Zoé": 12]["Zoé"];
    check(age == 12);
    check(age + 1 == 13);       // prouvé non null par la ligne d'avant
    let o: Objet? = Objet { };
    o?.nom = "b";
    check(o?.nom == "b");
    check(o.nom.length == 1);
}
test "nombre" { check(["Zoé": 12]["Zoé"] == 13); }
test "absent" { check(["Zoé": 12]["Max"] == 13); }
test "différent" { check(id<string>("a") != "a"); }
test "deux null" { check(id<string>(null) != id<string>(null)); }
test "décimal" { check(id<int>(3) == 3.5); }
test "struct" { check(id<Point>(Point { x: 1 }) == Point { x: 2 }); }
test "tableau" { check([1] == id<int[]>(null)); }
test "chaîne" { check(Objet { }.ami?.nom.length == 3); }
test "suite" { check(id<Objet>(Objet { })?.liste.length == 3); }
