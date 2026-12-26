// valeur ?? autre : la valeur, ou l'autre si elle est null. L'autre n'est calculée que si l'on en a besoin.
let DEFAUT = 80;
interface Animal { method(string) cri(); }
class Chien implements Animal { let nom: string = "Rex"; method(string) cri() { return "Ouaf"; } }
class Chat implements Animal { method(string) cri() { return "Miaou"; } }
struct Point { x: int; nom: string = "ici"; method avance() { x++; } }
enum Etat { Vide, Plein(texte: string) }
enum Sens { Nord, Sud }

class Reglages {
    static var port: int? = null;
    static var titre: string? = null;
    var volume: int?;
    var animal: Chien?;
    let valeur: int = lit("3") ?? 1;                       // aussi dans une valeur par défaut
    method(int) fort() { return volume ?? Reglages.port ?? DEFAUT; }
}

method(int?) lit(texte: string) { println("  lit ${texte}"); return texte.toInt(); }
method(string?) nomme(x: int) { return if (x > 0) "n${x}" else null; }
method(int) deux(a: int, b: int) { return a * 10 + b; }

method nombres() {
    let rien: int? = null;
    let sept: int? = 7;
    println("${rien ?? 1} ${sept ?? 1} ${rien ?? rien ?? 2} ${rien ?? sept ?? 2} ${sept ?? rien ?? 2}");
    println("${rien ?? 1 + 2} ${(rien ?? 1) + 2} ${10 * (sept ?? 0)} ${-(sept ?? 0)}");   // « + » avant « ?? »
    println("${rien ?? 0 > 3} ${sept ?? 0 > 3} ${sept ?? 0 == 7} ${!(rien ?? 0 == 0) || sept ?? 0 != 7}");
    let d: double? = null;
    let f: float? = 1.5;
    println("${d ?? 2} ${rien ?? 2.5} ${sept ?? 2.5} ${f ?? 3} ${f ?? 0.1}");               // au type commun
    let grand: double = rien ?? 4;
    let encore: int? = rien ?? rien;
    println("${grand} ${encore == null}");
    let vrai: bool? = null;
    let lettre: char? = null;
    if (vrai ?? true) { println(lettre ?? 'z'); }
    println(deux(lit("4") ?? 0, lit("x") ?? lit("5") ?? 9));
    var i: int? = 0;
    while (i ?? 9 < 3) { i = (i ?? 0) + 1; }
    println(i ?? -1);
    if (sept != null) { println(sept ?? 0); }               // inutile, mais correct
}

method textes() {
    let ages = ["Zoé": 12];
    println("${ages["Zoé"] ?? 0} ${ages["Max"] ?? 0} ${nomme(1) ?? "?"} ${nomme(0) ?? "?"} ${"12a".toInt() ?? -1}");
    println("[" + (nomme(0) ?? "vide") + "]${(nomme(3) ?? "vide").length}" + "${nomme(0) ?? nomme(4) ?? ""}");
    let texte = nomme(0) ?? "a${nomme(0) ?? "b${nomme(5) ?? ""}"}";
    println(texte);
    println(match (nomme(2) ?? "") { "n2" => "deux"; else => "autre"; });
    let t: string?[] = [null, "x", null];
    println(t.map(x => x ?? "-").join(""));
    println(t.filter(x => (x ?? "") != "").length);
    println(nomme(0) ?? ouiOuNon(true));
}
method(string) ouiOuNon(b: bool) { return nomme(0) ?? (if (b) "oui" else "non"); }

method objets() {
    let chien: Chien? = null;
    let animal: Animal? = null;
    println((chien ?? Chien { }).nom);
    println((animal ?? Chat { }).cri());
    println((chien ?? animal ?? Chien { }).cri());
    let a: Animal = chien ?? Chat { };                      // chacun s'adapte au type attendu
    let b: Animal[] = [Chien { }, chien ?? Chien { nom: "Tom" }];
    println("${a.cri()} ${b.length}");
    let p: Point? = null;
    var q = p ?? Point { x: 3 };
    q.avance();
    println("${q.x} ${(p ?? q).nom} ${p == null}");
    let e: Etat? = null;
    println(match (e ?? Etat.Plein("p")) { Vide => "vide"; Plein(x) => x; });
    let s: Sens? = Sens.Sud;
    println("${s ?? Sens.Nord} ${(s ?? Sens.Nord) == Sens.Sud}");
    let liste: int[]? = null;
    let fixe: int[2]? = null;
    println("${(liste ?? []).length} ${(liste ?? [1, 2])[1]} ${(fixe ?? [0; 2]).length} ${(fixe ?? [4, 5])[1]}");
    let table: int[string]? = null;
    println("${(table ?? []).length} ${(table ?? ["a": 1]).length}");
    let action: ((int) => int)? = null;
    println("${(action ?? (x => x + 1))(4)} ${(action ?? doubleur)(4)}");
    let partagée = Chien { nom: "Même" };
    let peut: Chien? = partagée;
    println((peut ?? Chien { }) == partagée);
    let reglages = Reglages { };
    port(reglages.fort());
    Reglages.port = 90; port(reglages.fort());
    reglages.volume = 5; port(reglages.fort());
    println("${reglages.valeur} ${Reglages.titre ?? "sans titre"} ${(reglages.animal ?? Chien { }).nom}");
    weak var faible: Chien? = partagée;
    println((faible ?? Chien { }).nom);
}
method(int) doubleur(x: int) { return x * 2; }
method port(x: int) { println("port ${x}"); }

// Une « var » partagée par une fonction, et lue des deux côtés.
method partages() {
    var nom: string? = null;
    let change = () => { nom = "changé"; return nomme(0); };
    println(nom ?? "avant");
    println("${change() ?? "x"} ${nom ?? "avant"}");
    let lire = () => nom ?? "rien";
    nom = null;
    println(lire());
    let choisit = (a: string?, b: string) => a ?? b;
    println(choisit(null, "b") + choisit("a", "b"));
}

// Partout où l'on attend une valeur.
class Noeud { var suite: Noeud?; var liste: int[]?; let nom: string = "n"; }
method ailleurs() {
    let noeud = Noeud { };
    let liste: int[]? = null;
    for (let x in liste ?? [7, 8]) { printf("${x} "); }
    for (let x in noeud.liste ?? noeud.suite?.liste ?? [1]) { printf("${x} "); }
    for (let c in noeud.suite?.nom ?? "ab") { printf("${c} "); }
    println("");
    println(match (lit("x") ?? 4) { 4 => "quatre"; else => "autre"; });
    match (noeud.suite?.nom) { null => println("null"); else => println("un nom"); }
    var x: int? = null;
    x = lit("y") ?? 3;
    println(x + 1);                                         // x n'est plus null
    let t = [lit("1") ?? 0, lit("z") ?? 2];
    let d = ["a": lit("5") ?? 1];
    println("${t[0]} ${t[1]} ${d["a"] ?? 0}");
}

method main() {
    ailleurs();
    nombres();
    textes();
    objets();
    partages();
}
