// Une tâche reçoit une copie de tout ce qu'elle utilise, quelle que soit la sorte de valeur.
exception Ennui { quoi: string[]; }
interface Bruit { method(string) crie(); }
abstract class Animal implements Bruit { let nom: string; var amis: Animal[] = []; constructor(nom: string) { this.nom = nom; } abstract method(string) crie(); }
class Chien extends Animal { var age: int = 3; constructor(n: string) { super(n); } override method(string) crie() { return "ouaf ${nom}"; } destructor() { println("- ${nom}"); } }
class Chat extends Animal { constructor(n: string) { super(n); } override method(string) crie() { return "miaou ${nom}"; } }
struct Cle { x: int; mot: string; }
struct Point { x: int; y: int; nom: string? = null; }
class Pile<T> { var t: T[] = []; method push(x: T) { t.push(x); } method(T?) haut() { return if (t.length == 0) null else t[t.length - 1]; } }
enum Arbre { Feuille(v: int), Noeud(g: Pile<Arbre>, n: string), Rien }
class Sac {
    var a: Animal?; var b: Bruit; var p: Point; var p3: Point[3]; var d: Point[string]; var cles: string[Cle]; var f: (int) => string; var e: Arbre; var c: char; var o: Point?; var tt: string[][]; var pile: Pile<Point>;
    var ch: Channel<int>; var ta: Task<string>;
}
class Cycle { weak var parent: Cycle? = null; var enfants: Cycle[] = []; var n: int = 0; }
method main() {
    let rex = Chien("Rex"); let tom = Chat("Tom"); rex.amis.push(tom); 
    var compteur = 0;
    let p = Pile<Arbre> { }; 
    p.push(Arbre.Feuille(4)); p.push(Arbre.Rien);
    let pp = Pile<Point> { }; pp.push(Point { x: 1, y: 2, nom: "pp" });
    let canal = Channel<int>();
    let sac = Sac { a: rex, b: rex, p: Point { x: 1, y: 2, nom: "é" }, p3: [Point { x: 7, y: 1 }; 3], d: ["un": Point { x: 1, y: 1, nom: "d" }], cles: [Cle { x: 5, mot: "é" }: "clé"],
        f: n => { compteur += n; return "${rex.nom} ${compteur}"; }, e: Arbre.Noeud(p, "n"), c: 'é', o: null, tt: [["a", "b"], [], ["c"]], pile: pp, ch: canal, ta: start(() => "résultat") };
    let t = start(() => {
        sac.a!.amis.push(Chien("Milou"));
        sac.p3[1].nom = "changé";
        sac.d["deux"] = Point { x: 2, y: 2 };
        sac.tt[1].push("z");
        println(sac.f(5) + sac.f(5));
        println(sac.b.crie() + " " + sac.a!.amis.map(x => x.crie()).join("/") + " ${sac.a == sac.b}");
        println("${sac.p} ${sac.p3} ${sac.d} ${sac.cles} ${sac.c} ${sac.tt}");
        println(sac.cles[Cle { x: 5, mot: "é" }] ?? "perdue");
        println(sac.pile.haut()!.nom ?? "?");
        match (sac.e) { Noeud(g, n) => println("${n} ${g.t.length}"); else => println("?"); }
        println(sac.ta.wait());
        sac.ch.send(12);
        return sac;
    });
    let autre = t.wait();
    println(canal.receive() ?? 0);
    println("${compteur} ${rex.amis.length} ${sac.p3[1]} ${sac.d.length} ${sac.tt}");
    println("${autre.f(1)} ${sac.f(1)} ${autre.a!.amis.length} ${autre.d.length} ${sac.ta.wait()} ${autre.ta.wait()}");
    let racine = Cycle { n: 1 };
    for (let i in 2..4) { racine.enfants.push(Cycle { parent: racine, n: i }); }
    let seul = racine.enfants[1];
    println(start(() => { return "${seul.parent == null} ${racine.enfants.map(e => string(e.parent!.n)).join(",")} ${racine.enfants[1] == seul}"; }).wait());
    println(start(() => seul.parent == null).wait());
    let u = start(() => { let z: int[] = []; throw Ennui { quoi: ["a", "b"] }; });
    try { u.wait(); } catch (e: Ennui) { println(e.quoi.join("+")); }
    var tab = [Point { x: 3, y: 1 }, Point { x: 4, y: 2, nom: "q" }];
    println(tab.parallelMap(q => { if (q.x > 9) { throw Ennui { quoi: [] }; } return Point { x: q.x * 2, y: q.y, nom: q.nom }; }));
    try { [1, 2, 3, 4, 5, 6, 7, 8, 9].parallelMap(n => { if (n % 4 == 0) { throw Ennui { quoi: ["${n}"] }; } return n; }); } catch (e: Ennui) { println(e.quoi); }
    let fixe: string[3] = ["x", "y", "z"];
    println(fixe.parallelMap(s => s + s));
    println(["b", "a"].parallelMap(crie2));

    // Un objet que seul son enfant connaît, par une référence faible.
    let familles = Channel<Cycle>();
    familles.send(famille());
    let recue = familles.receive()!;
    println("${recue.enfants[0].parent == recue} ${recue.enfants[0].n}");

    // Beaucoup d'objets que l'on retrouve deux fois restent les mêmes dans la copie.
    let meute: Cycle[] = [];
    for (let i in 1..500) { meute.push(Cycle { n: i }); }
    for (let i in 0..<500) { meute.push(meute[i]); }
    println(start(() => {
        var pareils = 0;
        for (let i in 0..<500) { if (meute[i] == meute[i + 500] && meute[i].n == i + 1) { pareils++; } }
        return pareils;
    }).wait());

    // Un dictionnaire où l'on a retiré des clés, et que l'on parcourt.
    let ages: string[string] = [];
    for (let i in 1..20) { ages["n° ${i}"] = "${i} ans"; }
    for (let i in 1..15) { ages.remove("n° ${i}"); }
    for (let nom, age in ages) {
        println(start(() => { ages["nouveau"] = nom + age; return "${ages}"; }).wait());
        break;
    }

    // Des struct qui peuvent être null.
    let peutEtre: Point? = Point { x: 1, y: 2, nom: "peut-être".toUpper() };
    let absent: Point? = null;
    let plusieurs: (Point?)[] = [peutEtre, null, Point { x: 3, y: 4, nom: "là".toUpper() }];
    println(start(() => "${peutEtre?.nom ?? "?"} ${absent == null} ${plusieurs}").wait());
    println(peutEtre!.nom!);

    let chemin = "/DEV/NULL".toLower();
    println(start(() => fileExists(chemin)).wait());
    let vide: string[] = [];
    println(vide.parallelMap(s => s.length));
}
method(Cycle) famille() {
    let mere = Cycle { n: 1 };
    mere.enfants.push(Cycle { parent: mere, n: 2 });
    return mere;
}
method(string) crie2(s: string) { return s.toUpper(); }
