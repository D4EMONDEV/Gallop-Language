// Un tableau écrit entre crochets prend la taille de celui auquel on le compare.
struct P { x: int; }
struct Bouton { nom: string; clic: () => void; }
let CARRES: int[3] = [0, 1, 4];
let EGAUX = CARRES == [0, 1]; //! Pour le tableau comparé, un « int[3] » attend 3 valeurs, et tu en donnes 2.
let BONS = CARRES == [0, 1, 4];
enum Arbre { Feuille, Branche(fils: Arbre[], action: () => void) }
let ARBRES = Arbre.Feuille == Arbre.Feuille; //! « == » ne compare pas les « Arbre » : la donnée « action » de « Branche » est de type « () => void ».
let LISTES = [Arbre.Feuille] != [Arbre.Feuille]; //! « != » ne compare pas les « Arbre[] » : la donnée « action » de « Branche » est de type « () => void ».

method main() {
    let t: int[3] = [1, 2, 3];
    let u: int[2] = [1, 2];
    let l = [1, 2, 3];
    println(t == [1, 2]); //! Pour le tableau comparé, un « int[3] » attend 3 valeurs, et tu en donnes 2.
    println([1, 2, 3, 4] != t); //! Pour le tableau comparé, un « int[3] » attend 3 valeurs, et tu en donnes 4.
    println(t == ["a", "b", "c"]); //! Pour un élément de tableau, j'attendais un « int », et tu donnes un « string ».
    println(t == [0; 4]); //! Pour le tableau comparé, un « int[3] » attend 3 valeurs, et tu en donnes 4.
    println(t == u); //! « == » ne s'applique pas à un « int[3] » et un « int[2] ».
    println(t == l); //! « == » ne s'applique pas à un « int[3] » et un « int[] ».
    println(l == [1, 2, 3]);
    let n: int[3]? = if (l.length > 2) t else null;
    println(n == [1, 2, 3] || [1, 2, 3] != n || t == n);
    println(n == [1, 2]); //! Pour le tableau comparé, un « int[3] » attend 3 valeurs, et tu en donnes 2.
    println(t == null); //! Cette valeur de type « int[3] » n'est jamais null.
    if (n != null) { println(n == [1, 2, 3] && t == n); }
    println(t < t); //! « < » ne s'applique pas à un « int[3] » et un « int[3] ».
    let p: P?[2] = [null, P { x: 1 }];
    println(p == p);
    println(p.contains(P { x: 1 })); //! « contains » ne sait pas comparer des « P? ». Solution : utilise « find » ou « any » avec une condition, « x => ... ».
    let b: Bouton[1] = [Bouton { nom: "a", clic: () => println("b") }];
    println(b == b); //! « == » ne compare pas les « Bouton[1] » : le champ « clic » est de type « () => void ».
}
