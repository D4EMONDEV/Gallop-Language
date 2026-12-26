// x is Cas : la valeur et le motif doivent aller ensemble.
enum Forme { Rond(r: int), Carre(c: int), Vide }
class Seul { let x: int; }
interface Animal { method(string) cri(); }
class Chien implements Animal { let nom: string; method(string) cri() { return nom; } }
exception Oups { }

method main() {
    let f = Forme.Rond(3);
    let a: Animal = Chien { nom: "a" };
    let peut: Seul? = null;
    println(f is Triangle); //! l'enum « Forme » n'a pas de cas « Triangle »
    println(f is Vide(x)); //! « Vide » ne transporte pas de données
    println(f is null); //! une valeur de type « Forme » n'est jamais null
    println(f is 3); //! ce motif est de type « int », mais la valeur examinée est de type « Forme »
    println(f is Forme.Vide);
    println(Seul { x: 1 } is Seul); //! aucune classe n'hérite de « Seul » : « is » n'a rien à distinguer
    println(peut is Seul); //! aucune classe n'hérite de « Seul » : « is » n'a rien à distinguer ; pour savoir si la valeur existe : « != null », ou if (let x = ...)
    println(a is Animal); //! cette valeur est toujours de type « Animal »
    println(a is Seul); //! ce cas n'arrive jamais : « Seul » n'implémente pas « Animal »
    println(3 is "a"); //! ce motif est de type « string », mais la valeur examinée est de type « int »
    println(1.5 is 1); //! « is » examine un enum, une interface, une classe, int, char, string ou bool, pas « double »
    println([1] is 1); //! « is » examine un enum, une interface, une classe, int, char, string ou bool, pas « int[] »
    println(null is null); //! « is » examine un enum, une interface, une classe, int, char, string ou bool, pas « null »
    println(3 is 5..4); //! cette suite est vide : son début dépasse sa fin
    println("a" is "a".."b"); //! une suite contient des « int » ou des « char », pas une valeur de type « string »
    println(!f is Vide); //! « ! » ne s'applique pas à « Forme »
    try { println(1 / 0); } catch (e) { println(e is Oups); } //! division par zéro | « is » ne distingue pas les erreurs ; écrivez un « catch » par type : catch (e: Type) { ... }
    f is Vide; //! cette expression n'a aucun effet
    println(a.nom); //! « Animal » n'a pas de champ « nom » : une interface ne donne accès qu'à ses méthodes
}
