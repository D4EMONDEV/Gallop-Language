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
    println(f is Triangle); //! L'enum « Forme » n'a pas de cas « Triangle ».
    println(f is Vide(x)); //! « Vide » ne transporte pas de données. Solution : retire les parenthèses.
    println(f is null); //! Une valeur de type « Forme » n'est jamais null.
    println(f is 3); //! Ce cas est de type « int », mais la valeur examinée est de type « Forme ».
    println(f is Forme.Vide);
    println(Seul { x: 1 } is Seul); //! « is » n'a rien à distinguer : aucune classe n'hérite de « Seul ».
    println(peut is Seul); //! « is » n'a rien à distinguer : aucune classe n'hérite de « Seul ». Solution : pour savoir si la valeur existe, écris « != null », ou « if (let x = ...) ».
    println(a is Animal); //! Cette valeur est toujours de type « Animal ».
    println(a is Seul); //! Ce cas n'arrive jamais : « Seul » n'implémente pas « Animal ».
    println(3 is "a"); //! Ce cas est de type « string », mais la valeur examinée est de type « int ».
    println(1.5 is 1); //! « is » examine un enum, une interface, une classe, int, char, string ou bool, pas un « double ».
    println([1] is 1); //! « is » examine un enum, une interface, une classe, int, char, string ou bool, pas un « int[] ».
    println(null is null); //! « is » examine un enum, une interface, une classe, int, char, string ou bool, pas un « null ».
    println(3 is 5..4); //! Cette suite ne contient rien : son début dépasse sa fin.
    println("a" is "a".."b"); //! Une suite contient des « int » ou des « char », et tu examines un « string ».
    println(!f is Vide); //! « ! » ne s'applique pas à un « Forme ».
    try { println(1 / 0); } catch (e) { println(e is Oups); } //! On ne peut pas diviser par zéro. Pourquoi : une division par 0 n'a pas de résultat. | « is » ne distingue pas les erreurs. Solution : écris un « catch » par type, « catch (e: Type) { ... } ».
    f is Vide; //! Cette ligne ne fait rien.
    println(a.nom); //! « Animal » n'a pas de champ « nom ». Pourquoi : une interface ne donne accès qu'à ses méthodes.
}
