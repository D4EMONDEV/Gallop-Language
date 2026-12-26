// Un objet sert de clé : c'est lui qui compte, et non ce qu'il contient.
interface Animal { method(string) cri(); }
class Chien implements Animal { let nom: string; method(string) cri() { return "ouaf"; } method(string) toString() { return "Chien ${nom}"; } }
class Chat implements Animal { method(string) cri() { return "miaou"; } destructor() { println("au revoir, chat"); } }
class Joueur { let nom: string; }
struct Duo { a: Joueur; b: Joueur; }
class Fin {
    let n: int;
    destructor() {      // peut encore se servir du dictionnaire dont cet objet était une clé
        println("fin ${n}, reste ${Registre.vus.length}");
        if (n == 2) { Registre.vus[Fin { n: 3 }] = 3; }
    }
}
class Registre { static var vus: int[Fin] = []; }        // lâché après « main », et ses clés avec lui
class Noeud { let nom: string; let voisins: int[Noeud] = []; }

method main() {
    let zoe = Joueur { nom: "Zoé" };
    let max = Joueur { nom: "Max" };
    let autre = Joueur { nom: "Zoé" };
    let points: int[Joueur] = [zoe: 3];
    points[max] = 5;
    points[zoe] = points.get(zoe, 0) + 1;
    println("${points[zoe] ?? 0} ${points[max] ?? 0} ${points[autre] ?? 0} ${points.length}");
    for (let j, n in points) { println("${j.nom} : ${n}"); }
    println(points.keys().map(j => j.nom).join(", "));
    println(points.contains(autre));
    println(points.remove(zoe));
    println(points.remove(zoe));
    println(points[zoe] ?? -1);

    let duos: string[Duo] = [];
    duos[Duo { a: zoe, b: max }] = "Zoé et Max";
    println(duos[Duo { a: zoe, b: max }] ?? "rien");
    println(duos[Duo { a: max, b: zoe }] ?? "rien");
    println(duos[Duo { a: autre, b: max }] ?? "rien");

    let cris: int[Animal] = [];
    let rex = Chien { nom: "Rex" };
    cris[rex] = 1;
    if (true) { cris[Chat { }] = 2; }
    let meme: Animal = rex;
    cris[meme] = cris.get(meme, 0) + 10;
    println(cris[rex] ?? 0);
    println(cris.length);
    cris.clear();
    println("vide");
    let chiens = [rex: "a", Chien { nom: "Tom" }: "b"];
    println(chiens);
    println(chiens == chiens.copy());
    println(chiens == [Chien { nom: "Rex" }: "a", Chien { nom: "Tom" }: "b"]);
    println(chiens == [chiens.keys()[1]: "b", rex: "a"]);

    let a = Noeud { nom: "a" }; let b = Noeud { nom: "b" };
    a.voisins[b] = 4; b.voisins[b] = 0;
    println(a.voisins[b] ?? 0);
    b.voisins.clear();
    let beaucoup: int[Joueur] = [];
    let tous = [0; 5000].map(x => Joueur { nom: "j" });
    for (let i, j in tous) { beaucoup[j] = i; }
    var bon = beaucoup.length == 5000;
    for (let i, j in tous) { bon = bon && beaucoup[j] == i; }
    for (let i, j in tous) { if (i % 3 == 0) { beaucoup.remove(j); } }
    for (let i, j in tous) { bon = bon && beaucoup.contains(j) == (i % 3 != 0); }
    println(bon);
    Registre.vus[Fin { n: 1 }] = 1;
    Registre.vus[Fin { n: 2 }] = 2;
    println("dernière ligne");
}
