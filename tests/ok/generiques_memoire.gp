// Chaque version libère ce qu'elle contient ; un T sans référence ne coûte rien.
class Suivi { let nom: string; destructor() { println("fin ${nom}"); } }
class Boite<T> { var x: T; destructor() { println("boîte fermée"); } }
struct Duo<T> { a: T; b: T; method echange() { let t = a; a = b; b = t; } method remplit(x: T) { a = x; b = x; } }
enum Choix<T> { Un(x: T), Deux(x: T, y: T), Aucun }
class Noeud<T> { let v: T; weak var parent: Noeud<T>? = null; let fils: Noeud<T>[] = []; method ajoute(v: T) { let n = Noeud { v: v }; n.parent = this; fils.push(n); } }
class Partage<T> { let actions: ((T) => void)[] = []; method abonne(f: (T) => void) { actions.push(f); } method envoie(x: T) { for (let f in actions) { f(x); } } }
struct Tampon<T> { cases: T[4]; n: int = 0; method ajoute(x: T) { cases[n % 4] = x; n++; } }

method main() {
    let b = Boite { x: Suivi { nom: "a" } };
    b.x = Suivi { nom: "b" };
    var d = Duo { a: Suivi { nom: "c" }, b: Suivi { nom: "d" } };
    d.echange();
    println("${d.a.nom} ${d.b.nom}");
    var e = d;
    d.remplit(Suivi { nom: "e" });
    println("${e.a.nom} ${d.a.nom}");
    var c = Choix.Deux(Suivi { nom: "f" }, Suivi { nom: "g" });
    c = Choix.Aucun;
    let arbre = Noeud { v: "racine" };
    arbre.ajoute("feuille");
    println(arbre.fils[0].parent!.v);
    let p = Partage<string> { };
    var total = 0;
    p.abonne(s => { total += s.length; });
    p.abonne(s => println("reçu ${s}"));
    p.envoie("bonjour");
    println(total);
    var t = Tampon { cases: ["", "", "", ""] };
    for (let i in 1..6) { t.ajoute("n${i}"); }
    println(t);
    var entiers: Tampon<int> = Tampon { cases: [0; 4] };
    entiers.ajoute(5);
    println(entiers == Tampon { cases: [5, 0, 0, 0], n: 1 });
    println("fin de main");
}
