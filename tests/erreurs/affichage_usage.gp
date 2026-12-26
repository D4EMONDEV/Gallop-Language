// Une valeur T? se teste avant d'être affichée, même si elle s'affiche dans une struct.
struct P { x: int; y: int?; }
class Chien { let nom: string; }
method facultatifs(p: P?, t: int[]?, c: Chien) {
    println(p); //! une valeur de type « P? » ne peut pas être affichée ; testez d'abord qu'elle n'est pas null
    println("${t}"); //! une valeur de type « int[]? » ne peut pas être affichée ; testez d'abord
    let q = string(p); //! conversion impossible de « P? » vers « string » ; testez d'abord qu'elle n'est pas null
    println(q + "!");
    if (p != null) { println(p); println(p.y); } //! une valeur de type « int? » ne peut pas être affichée ; testez d'abord
    println(p ?? P { x: 1 });
    println(null); //! une valeur de type « null » ne peut pas être affichée
    println("a" + P { x: 1 }); //! utilisez l'interpolation
    let u: string = P { x: 1 }; //! « string » attendu, « P » reçu ; utilisez string(...)
    println([P { x: 1 }].join(" ")); //! convertissez-les d'abord : map(x => string(x))
    println([c].join(" ")); //! « join » assemble des string, pas des « Chien »
    println(5.toString()); //! « int » n'a pas de méthode « toString » ; utilisez string(...)
    println([1].toString()); //! « int[] » n'a pas de méthode « toString » ; utilisez string(...)
    println(["a": 1].toString()); //! n'a pas de méthode « toString » ; utilisez string(...)
    println(P { x: 1 }.toString()); //! « P » n'a pas de méthode « toString » ; utilisez string(...)
    println(c.toString()); //! « Chien » n'a pas de méthode « toString »
}
