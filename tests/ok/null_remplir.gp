// place ??= valeur : range la valeur si la place contient null. Sinon, la valeur n'est même pas calculée.
class Page {
    let nom: string;
    var titre: string?;
    var suite: Page?;
    weak var retour: Page?;
    var taille: int?;
    var bord: Bord?;
    static var cache: string? = null;
    static var total: int? = null;
    destructor() { println("  fin de ${nom}"); }
    method(string) intitule() { titre ??= texte("Sans titre"); return titre!; }
    method(int) aire() { this.taille ??= 12; return taille ?? 0; }
    static method(string) lit() { cache ??= texte("lu"); return cache!; }
}
struct Bord {
    trait: int?;
    couleur: string?;
    method regle() { trait ??= 1; couleur ??= texte("noir"); }              // modifie la struct
    method(string) decrit() { return "${trait ?? 0} ${couleur ?? "sans couleur"}"; }
}
method(string) texte(t: string) { println("  calcule ${t}"); return t; }
method(int) rang(n: int) { println("  rang ${n}"); return n; }

method variables() {
    var n: int? = null;
    n ??= 4;
    println(n + 1);                         // n n'est plus null
    n ??= rang(5);                          // inutile, mais correct
    n = null;
    let peut: int? = null;
    n ??= peut;                             // toujours null
    println(n == null);
    n ??= peut ?? 6;
    println(n * 2);
    var d: double? = null;
    d ??= 3;                                // devient un double
    println(d);
    var nom: string? = null;
    let lire = () => nom ?? "rien";
    let remplir = () => { nom ??= texte("rempli"); };
    println(lire());
    remplir(); remplir();
    println(lire());
    var f: ((int) => int)? = null;
    f ??= x => x + 1;
    println(f(1));
    for (var i: int? = null; (i ?? 0) < 2; i = (i ?? 0) + 1) { i ??= 0; print(i); }
    println("");
}
method print(x: int) { printf("${x} "); }

method objets() {
    let page = Page { nom: "A" };
    println(page.intitule() + ", " + page.intitule());
    println(page.aire());
    page.suite ??= Page { nom: "B" };
    page.suite ??= Page { nom: "jamais" };
    page.suite!.retour ??= page;
    println(page.suite?.retour?.nom ?? "perdu");
    let autre = Page { nom: "C" };
    autre.retour = Page { nom: "D" };       // disparaît aussitôt
    autre.retour ??= page;                  // la place est donc de nouveau à null
    autre.retour ??= autre;
    println(autre.retour?.nom ?? "perdu");
    var p: Page? = page;
    p ??= Page { nom: "jamais" };
    println(p.nom);
    weak var faible: Page? = null;
    faible ??= page;
    println(faible?.nom ?? "perdu");
    page.suite = null;
    println(Page.lit() + Page.lit() + (Page.cache ?? ""));
    Page.total ??= 3;
    Page.total ??= rang(4);
    println(Page.total ?? 0);
}

method structs() {
    var b = Bord { };
    println(b.decrit());
    b.regle(); b.regle();
    println(b.decrit());
    b.couleur = null;
    b.couleur ??= "bleu";
    println(b.decrit());
    let page = Page { nom: "E" };
    page.bord ??= b;
    page.bord ??= Bord { couleur: texte("jamais") };
    println(page.bord?.decrit() ?? "sans bord");
    let bords = [Bord { }, b];
    bords[rang(0)].trait ??= 8;             // l'indice n'est calculé qu'une fois
    bords[rang(1)].trait ??= 9;
    println(bords.map(x => x.decrit()).join(" ; "));
}

method tableaux() {
    let t: string?[] = [null, "b", null];
    t[rang(0)] ??= texte("a");
    t[rang(1)] ??= texte("z");
    println(t.map(x => x ?? "-").join(""));
    t[2] ??= allonge(t);                    // la valeur modifie le tableau
    println(t.map(x => x ?? "-").join(""));
    var g: int?[2][2] = [[null; 2]; 2];
    g[1][rang(0)] ??= 7;
    println("${g[0][0] ?? 0} ${g[1][0] ?? 0}");
    var fixe: int[2]? = null;
    fixe ??= [1, 2];
    println(fixe[1]);
}
method(string) allonge(t: string?[]) { for (let k in [1, 2, 3, 4, 5, 6, 7, 8, 9]) { t.push("+"); } return "c"; }

method dictionnaires() {
    let groupes: string[][string] = [];
    for (let mot in ["pomme", "ananas", "poire", "abricot"]) {
        groupes[mot[0] + ""] ??= [];
        groupes[mot[0] + ""]?.push(mot);
    }
    for (let k, v in groupes) { println("${k} : ${v.join(", ")}"); }
    let ages = ["Zoé": 12];
    ages["Zoé"] ??= rang(1);
    ages["Max"] ??= rang(2);
    println("${ages["Zoé"] ?? 0} ${ages["Max"] ?? 0} ${ages.length}");
    let peut: int?[string] = ["a": null, "b": 5];
    peut["a"] ??= rang(3);                  // la clé existe, mais sa valeur est null
    peut["b"] ??= rang(4);
    peut["c"] ??= null;                     // ajoute la clé
    println("${peut["a"] ?? 0} ${peut["b"] ?? 0} ${peut["c"] ?? 0} ${peut.length}");
    let bords: Bord?[int] = [];
    bords[1] ??= Bord { trait: 2 };
    println(bords[1]?.decrit() ?? "absent");
    let recursif: int[int] = [];
    recursif[1] ??= ajoute(recursif);       // la valeur ajoute elle-même la clé : la dernière écriture gagne
    println("${recursif[1] ?? 0} ${recursif.length}");
}
// La valeur fait disparaître ce qui contient la place : l'objet, le tableau et la clé restent en vie jusqu'au bout.
class Coffre {
    var page: Page?;
    var pages: Page[string] = [];
    var textes: string?[] = [null];
    method(string) perd() { page = null; println("  page perdue"); return "x" + "y"; }
    method(Page) change() { pages = []; println("  dictionnaire remplacé"); return Page { nom: "neuve" }; }
    method(string) raccourcit() { textes = ["autre"]; println("  tableau remplacé"); return "z"; }
}
method disparitions() {
    let c = Coffre { page: Page { nom: "P" } };
    c.page!.titre ??= c.perd();
    c.pages["a"] = Page { nom: "ancienne" };
    c.pages["b" + ""] ??= c.change();
    println(c.pages.length);
    let gardes = c.textes;
    c.textes[0] ??= c.raccourcit();
    println("${c.textes[0] ?? ""} ${gardes[0] ?? ""}");
}

// Les objets temporaires d'une valeur disparaissent dès qu'elle est rangée ; ceux de la place, à la fin de l'instruction.
method temporaires() {
    let noms: string[string] = [];
    noms["a"] ??= Page { nom: texte("T1") }.nom;
    noms["a"] ??= Page { nom: texte("T2") }.nom;
    var nom: string? = null;
    nom ??= Page { nom: "T3" }.nom + noms.get("a", "");
    println(nom + (Page { nom: "T4" }.titre ?? Page { nom: "T5" }.nom));
}
method(int) ajoute(d: int[int]) { for (let k in [1, 2, 3, 4, 5, 6, 7, 8, 9]) { d[k] = 0; } return 99; }

method main() {
    variables();
    objets();
    structs();
    tableaux();
    dictionnaires();
    disparitions();
    temporaires();
}
