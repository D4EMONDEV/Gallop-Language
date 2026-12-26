// Le corps d'une classe générique est vérifié pour chaque type dont le programme se sert.
class Joueur { let nom: string; }
class Pile<T> {
    var t: T[] = [];
    var absent: Absent? = null; //! type inconnu « Absent »
    method(T) total() { return t.sum(); } //! « sum » additionne des nombres, pas des « Joueur » ; obtenez-les d'abord avec map(x => ...)
    method(bool) contient(x: T) { return t.contains(x); }
    method faute() { inconnu(3); let a: int = "x"; } //! méthode inconnue « inconnu » | variable « a » : « int » attendu, « string » reçu
    method jamaisAppelee() { t.foo(); autre(); } //! méthode inconnue « autre »
    method accepteTout(x: T) { x.zut(); let y = x + 1; if (x) { } } //! « int » n'a pas de méthode « zut » | condition : « bool » attendu, « int » reçu | « + » ne s'applique pas à « string » et « int » ; utilisez l'interpolation "${...}"
    method(string) texte(x: T) { return "${x}"; } //! une valeur de type « Joueur » ne peut pas être affichée ; ajoutez « method(string) toString() » à « Joueur »
    method(int) retour() { } //! « retour » peut se terminer sans renvoyer de valeur de type « int »
}
method(T) grand<T>(a: T, b: T) { return if (a > b) a else b; } //! « > » ne s'applique pas à « string » et « string »
method(int) longueur<T>(x: T) { return x.length; } //! « int » n'a pas de champs
method cree<T>(x: T) { let y = T { }; let z = T(); println(T); T.zut(); } //! « T » est un type ; une valeur se crée avec T { champ: valeur } | « T » est un type, pas une valeur | « Pile » n'a pas de membre « static » « zut » | « T » est ici « int », qui ne se crée pas avec des accolades | « T » est un type, pas une valeur
method jamais<T>(x: T) { let a: T[] = x; zut(); x.foo(); } //! méthode inconnue « zut »
method(T) rien<T>() { return null; } //! valeur renvoyée : « int » ne peut pas être null ; déclarez le type « int? »
method interne<T>(x: T) { grand(x, x); }
method main() {
    let p = Pile<Joueur> { };
    p.total();
    p.contient(Joueur { nom: "a" });
    println(p.texte(p.t[0]));
    Pile<int> { }.total();
    Pile<int> { }.accepteTout(3);
    Pile<string> { }.accepteTout("a");
    grand("a", "b");
    grand(1, 2);
    longueur("abc"); longueur([1]); longueur(3);
    cree(p); cree(1);
    let r: int = rien();
    interne("a");
}
