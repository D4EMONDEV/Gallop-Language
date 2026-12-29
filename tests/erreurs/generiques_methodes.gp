// Des méthodes génériques mal déclarées.
class Boite<T> {
    var x: T;
    method(T) lit<T>(x: T) { return x; } //! « T » est déjà le nom d'un type à choisir de « Boite<T> ». Solution : donne-lui un autre nom.
    method(U) choix<U, U>(x: U) { return x; } //! Deux types à choisir s'appellent « U ».
    method(string) toString<U>() { return ""; } //! « toString » n'a pas de types à choisir. Pourquoi : ce n'est pas le programme qui l'appelle.
    override method rien<U>(x: U) { } //! « rien » ne remplace rien : « Boite » n'hérite d'aucune classe et n'implémente aucune interface. Solution : retire « override ».
}
interface Vue { method voir<T>(x: T); } //! Une méthode d'interface n'a pas de types à choisir. Solution : donne-les à l'interface, « interface Vue<T> ».
interface Autre<T> { method(T) prend(); method(T) donne(x: T); }
class Moi implements Autre<int> { method(int) prend() { return 1; } method(string) donne(x: int) { return ""; } } //! Dans l'interface « Autre<int> », « donne(int) » renvoie un « int », et ici, elle renvoie un « string ».
class Toi implements Autre { } //! « Autre » attend un type. Solution : écris par exemple « Autre<int> ».
class Lui implements Autre<int, int> { } //! « Autre<T> » attend 1 type, et tu en donnes 2.
class Elle<T> implements Autre<T> { method(T) prend() { return donne(1); } } //! Il manque à « Elle » ce que demande « Autre<T> » : « method(T) donne(x: T) ». | Je ne connais pas la méthode « donne ».
class Nous implements Autre<int>, Autre<string> { method(int) prend() { return 1; } method(int) donne(x: int) { return 1; } method(string) donne(x: string) { return ""; } } //! Dans l'interface « Autre<string> », « prend() » renvoie un « string », et ici, elle renvoie un « int ».
method p<T>(x: T) { }
method p<U>(y: U) { } //! « p(U) » existe déjà avec ces paramètres.
method q<T>(x: T, y: int) { }
method q<T>(x: T, y: string) { }
method Boite2<Boite>(x: int) { } //! « Boite » est déjà le nom d'un type. Solution : donne un autre nom à celui que l'on choisira plus tard, comme « T ».
test "x" { }
method main<T>() { } //! « main » n'a pas de types à choisir. Pourquoi : ce n'est pas le programme qui l'appelle.
