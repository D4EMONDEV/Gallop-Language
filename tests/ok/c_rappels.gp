// Ce que le C utilise reste en vie jusqu'à la fin de l'appel, même si la fonction qu'il appelle le remplace.
extern "c_rappels.c" {
    struct Fiche { nom: string; n: int; }
    method(string) garde(s: string, f: () => void);
    method(int) somme(t: int[], n: int, f: () => void);
    method(int) taille(a: Fiche, f: () => void);
    method(int) adresse(a: Fiche?, f: () => void);
}
class G {
    static var nom: string = "";
    static var t: int[] = [];
    static var f: Fiche? = null;
    var champ: string = "";
}
method neuf(s: string) { G.nom = "neuf ${s}"; G.t = [1, 2, 3]; G.f = Fiche { nom: "fiche ${s}", n: 1 }; }
method vide() { G.nom = "x"; G.t = []; G.f = null; }
method main() {
    neuf("a");
    println(garde(G.nom, () => vide()));
    neuf("b");
    println("${somme(G.t, G.t.length, vide)}");
    neuf("c");
    println("${taille(G.f!, vide)}");
    neuf("d");
    println("${adresse(G.f, vide)}");
    var s = "z".alignRight(5);
    println(garde(s, vide));
}
