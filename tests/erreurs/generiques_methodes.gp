// Des méthodes génériques mal déclarées.
class Boite<T> {
    var x: T;
    method(T) lit<T>(x: T) { return x; } //! « T » est déjà le nom d'un type à choisir de « Boite<T> » ; donnez-en un autre
    method(U) choix<U, U>(x: U) { return x; } //! deux types à choisir portent le nom « U »
    method(string) toString<U>() { return ""; } //! « toString » n'a pas de types à choisir : ce n'est pas le programme qui l'appelle
    override method rien<U>(x: U) { } //! « rien » ne remplace rien : « Boite » n'hérite d'aucune classe et n'implémente aucune interface
}
interface Vue { method voir<T>(x: T); } //! une méthode d'interface n'a pas de types à choisir ; donnez-les à l'interface : interface Vue<T>
interface Autre<T> { method(T) prend(); method(T) donne(x: T); }
class Moi implements Autre<int> { method(int) prend() { return 1; } method(string) donne(x: int) { return ""; } } //! « donne(int) » renvoie « int » dans l'interface « Autre<int> », pas « string »
class Toi implements Autre { } //! « Autre » attend un type, comme dans Autre<int>
class Lui implements Autre<int, int> { } //! « Autre<T> » attend 1 type, 2 donnés
class Elle<T> implements Autre<T> { method(T) prend() { return donne(1); } } //! il manque à « Elle » ce que demande « Autre<T> » : method(T) donne(x: T) | méthode inconnue « donne »
class Nous implements Autre<int>, Autre<string> { method(int) prend() { return 1; } method(int) donne(x: int) { return 1; } method(string) donne(x: string) { return ""; } } //! « prend() » renvoie « string » dans l'interface « Autre<string> », pas « int »
method p<T>(x: T) { }
method p<U>(y: U) { } //! « p(U) » est déjà définie avec ces paramètres
method q<T>(x: T, y: int) { }
method q<T>(x: T, y: string) { }
method Boite2<Boite>(x: int) { } //! « Boite » est déjà le nom d'un type ; donnez-en un autre à celui que l'on choisira plus tard, comme T
test "x" { }
method main<T>() { } //! « main » n'a pas de types à choisir : ce n'est pas le programme qui l'appelle
