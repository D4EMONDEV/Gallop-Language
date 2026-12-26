// objet?.nom et objet?.nom(valeurs) : null si l'objet est null ; rien d'autre n'est alors calculé.
class Joueur {
    let nom: string;
    var ami: Joueur?;
    weak var suivi: Joueur?;
    var score: int = 0;
    var bonus: int?;
    var place: Point?;
    let objets: string[] = [];
    let gagne: (int) => string = n => "+${n}";
    method salue() { println("Salut, ${nom} !"); }
    method(int) ajoute(n: int) { score += n; return score; }
    method(string) ajoute(texte: string) { return nom + texte; }
    method(Joueur?) suivant() { return ami; }
    method(bool) est(autre: Joueur) { return this == autre; }
    static method(Joueur?) cherche(nom: string) { return if (nom == "") null else Joueur { nom: nom }; }
}
struct Point { x: int; y: int; nom: string? = null; method(int) somme() { return x + y; } }
interface Parle { method(string) mot(); method(string) deux() { return mot() + mot(); } }
class Zoé implements Parle { method(string) mot() { return "zo"; } }
enum Sens { Nord, Sud  method(Sens) inverse() { return if (this == Sens.Nord) Sens.Sud else Sens.Nord; } }

method(int) calcule(n: int) { println("  calcule ${n}"); return n; }

method champs(a: Joueur, b: Joueur) {
    println("${a.ami?.nom ?? "personne"} ${b.ami?.nom ?? "personne"} ${b.ami == null}");
    println("${a.ami?.score ?? -1} ${b.ami?.score ?? -1} ${a.ami?.bonus ?? -1}");     // un int? reste un int?
    println("${a.ami?.ami?.ami?.nom ?? "au bout"} ${a.ami?.ami == null}");
    let nom: string? = a.ami?.nom;
    let absent = b.ami?.nom;                                // string?
    println("${nom!} ${absent == null} ${a.ami?.objets?.length ?? -1}");
    println("${a.place?.x ?? 0} ${b.place?.x ?? 0} ${a.place?.nom?.length ?? 0} ${a.place?.somme() ?? 0}");
}

method appels(a: Joueur, b: Joueur) {
    a.ami?.salue();
    b.ami?.salue();
    println("${a.ami?.ajoute(calcule(1)) ?? 0} ${b.ami?.ajoute(calcule(2)) ?? 0}");
    a.ami?.ajoute(calcule(3));                              // la valeur renvoyée peut être ignorée
    b.ami?.ajoute(calcule(4));
    println("${a.ami?.ajoute("!") ?? ""} ${a.ami?.suivant()?.nom ?? "fin"} ${a.ami?.gagne(5) ?? ""} ${b.ami?.gagne(5) ?? ""}");
    let ami = a.ami;
    println("${ami?.est(ami) ?? false} ${ami?.est(a) ?? true}");    // dans les parenthèses, « ami » n'est pas null
    println("${Joueur.cherche("Ana")?.nom ?? "?"} ${Joueur.cherche("")?.nom ?? "?"}");
    let noms = ["x", ""].map(n => Joueur.cherche(n)?.ajoute("+") ?? "-");
    println(noms.join(" "));
    for (let j in [a, b]) { j.ami?.salue(); }
    let saluer = (j: Joueur?) => { j?.salue(); };
    saluer(a);
    saluer(null);
}

method autres() {
    let texte: string? = "un deux";
    let rien: string? = null;
    println("${texte?.length ?? 0} ${rien?.length ?? 0} ${texte?.split(' ')?.length ?? 0} ${texte?.contains("un") ?? false}");
    println("${texte?.toInt() ?? -1} ${rien?.toInt() ?? -2}");
    let liste: int[]? = [3, 1, 2];
    let vide: int[]? = null;
    liste?.push(4);
    vide?.push(calcule(9));
    liste?.sort();
    println("${liste?.map(x => x * 2)?.map(x => string(x))?.join(",") ?? ""} ${vide?.find(x => x > 0) ?? -1} ${liste?.pop() ?? 0}");
    println("${liste?.any(x => x == 3) ?? false} ${liste?.find(x => x > 5) ?? -1}");
    let table: int[string]? = ["a": 1];
    println("${table?.get("b", 7) ?? 0} ${table?.contains("a") ?? false} ${table?.length ?? 0}");
    let groupes = ["a": [1, 2]];
    groupes["a"]?.push(3);
    groupes["b"]?.push(calcule(8));
    println("${groupes["a"]?.length ?? 0} ${groupes["b"]?.length ?? 0}");
    let parle: Parle? = Zoé { };
    let muet: Parle? = null;
    println("${parle?.mot() ?? ""} ${parle?.deux() ?? ""} ${muet?.deux() ?? "chut"}");
    let sens: Sens? = Sens.Nord;
    let perdu: Sens? = null;
    println("${sens?.inverse() ?? Sens.Nord} ${perdu?.inverse() ?? Sens.Nord}");
    let fixe: int[3]? = [1, 2, 3];
    println("${fixe?.length ?? 0} ${fixe?.contains(2) ?? false}");
}

// Une référence faible, et une variable que l'objet lui-même remplace pendant l'appel.
class Boite {
    var contenu: Boite?;
    let nom: string;
    destructor() { println("  fin de ${nom}"); }
    method(string) vide(autre: Boite) { autre.contenu = null; println("  vidée"); return "encore là : ${nom}"; }
}
method durées() {
    let a = Joueur { nom: "A", ami: Joueur { nom: "B" } };
    a.suivi = a.ami;
    montre(a.suivi?.nom);
    a.ami = null;
    montre(a.suivi?.nom);
    let b = Boite { nom: "dehors", contenu: Boite { nom: "dedans" } };
    montre(b.contenu?.vide(b));
    montre(b.contenu?.nom);
    var c: Boite? = Boite { nom: "c" };
    let oublie = () => { c = null; return b; };
    montre(c?.vide(oublie()));
    montre(c?.nom);
    let d: Boite? = b;
    if (d != null) { montre(d?.nom); }                      // inutile, mais correct
}
method montre(texte: string?) { println(texte ?? "rien"); }

method main() {
    let a = Joueur { nom: "Zoé", ami: Joueur { nom: "Luc" }, place: Point { x: 3, y: 4, nom: "ici" } };
    let b = Joueur { nom: "Tom" };
    champs(a, b);
    appels(a, b);
    autres();
    durées();
}
