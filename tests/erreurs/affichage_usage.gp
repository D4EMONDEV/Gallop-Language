// Une valeur T? se teste avant d'être affichée, même si elle s'affiche dans une struct.
struct P { x: int; y: int?; }
class Chien { let nom: string; }
method facultatifs(p: P?, t: int[]?, c: Chien) {
    println(p); //! Je ne sais pas afficher un « P? ». Solution : teste d'abord qu'il n'est pas null, ou donne une autre valeur avec « ?? ».
    println("${t}"); //! Je ne sais pas afficher un « int[]? ». Solution : teste d'abord qu'il n'est pas null, ou donne une autre valeur avec « ?? ».
    let q = string(p); //! Je ne sais pas faire un texte avec un « P? ». Solution : teste d'abord qu'il n'est pas null, ou donne une autre valeur avec « ?? ».
    println(q + "!");
    if (p != null) { println(p); println(p.y); } //! Je ne sais pas afficher un « int? ». Solution : teste d'abord qu'il n'est pas null, ou donne une autre valeur avec « ?? ».
    println(p ?? P { x: 1 });
    println(null); //! Je ne sais pas afficher un « null ».
    println("a" + P { x: 1 }); //! « + » ne s'applique pas à un « string » et un « P ». Solution : mets la valeur dans le texte, « "${...}" ».
    let u: string = P { x: 1 }; //! Pour la variable « u », j'attendais un « string », et tu donnes un « P ». Solution : utilise « string(...) » ou « "${...}" ».
    println([P { x: 1 }].join(" ")); //! « join » assemble des textes, pas des « P ». Solution : convertis-les d'abord avec « map(x => string(x)) ».
    println([c].join(" ")); //! « join » assemble des textes, pas des « Chien ».
    println(5.toString()); //! « int » n'a pas de méthode « toString ». Solution : utilise « string(...) ».
    println([1].toString()); //! « int[] » n'a pas de méthode « toString ». Solution : utilise « string(...) ».
    println(["a": 1].toString()); //! « int[string] » n'a pas de méthode « toString ». Solution : utilise « string(...) ».
    println(P { x: 1 }.toString()); //! « P » n'a pas de méthode « toString ». Solution : utilise « string(...) ».
    println(c.toString()); //! « Chien » n'a pas de méthode « toString ».
}
