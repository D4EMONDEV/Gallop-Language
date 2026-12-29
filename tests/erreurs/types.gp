class P { let nom: string; var pv: int; method soigne(n: int) { pv += n; } }
struct S { x: int; }

method(int) f(a: int) { return a; }
method rien() {}

method main() {
    let a: int = "x"; //! Pour la variable « a », j'attendais un « int », et tu donnes un « string ».
    let b: int = 2.5; //! Pour la variable « b », j'attendais un « int », et tu donnes un « double ». Solution : convertis-le avec « int(...) ».
    let c: string = 5; //! Pour la variable « c », j'attendais un « string », et tu donnes un « int ». Solution : utilise « string(...) » ou « "${...}" ».
    let d = rien(); //! Cet appel ne renvoie aucune valeur.
    let e = null; //! Avec null seul, je n'arrive pas à deviner le type de « e ». Solution : écris-le, « e: Type? = null ».
    let g: Inconnu = 1; //! Je ne connais pas le type « Inconnu ».
    let h: void = 1; //! « void » ne sert que comme type de retour d'une méthode.
    let i: void? = 1; //! « void » ne sert que comme type de retour d'une méthode.
    var j: int; //! « j » n'a pas de valeur de départ. Solution : ajoute « = ... ».
    println("a" + 1); //! « + » ne s'applique pas à un « string » et un « int ». Solution : mets la valeur dans le texte, « "${...}" ».
    println("${S { x: 1 }.y}"); //! « S » n'a pas de champ « y ».
    println(P { nom: "a", pv: 1 }); //! Je ne sais pas afficher un « P ». Solution : ajoute « method(string) toString() » à « P ».
    if (1) {} //! Pour la condition, j'attendais un « bool », et tu donnes un « int ». Solution : compare ce nombre, « (...) != 0 ».
    let k = 1 && true; //! Pour chaque côté de « && », j'attendais un « bool », et tu donnes un « int ». Solution : compare ce nombre, « (...) != 0 ».
}
