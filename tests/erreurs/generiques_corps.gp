// Le corps d'une classe générique est vérifié pour chaque type dont le programme se sert.
class Joueur { let nom: string; }
class Pile<T> {
    var t: T[] = [];
    var absent: Absent? = null; //! Je ne connais pas le type « Absent ».
    method(T) total() { return t.sum(); } //! « sum » additionne des nombres, pas des « Joueur ». Solution : obtiens-les d'abord avec « map(x => ...) ».
    method(bool) contient(x: T) { return t.contains(x); }
    method faute() { inconnu(3); let a: int = "x"; } //! Je ne connais pas la méthode « inconnu ». | Pour la variable « a », j'attendais un « int », et tu donnes un « string ».
    method jamaisAppelee() { t.foo(); autre(); } //! Je ne connais pas la méthode « autre ».
    method accepteTout(x: T) { x.zut(); let y = x + 1; if (x) { } } //! « int » n'a pas de méthode « zut ». | Pour la condition, j'attendais un « bool », et tu donnes un « int ». Solution : compare ce nombre, « (...) != 0 ». | « + » ne s'applique pas à un « string » et un « int ». Solution : mets la valeur dans le texte, « "${...}" ».
    method(string) texte(x: T) { return "${x}"; } //! Je ne sais pas afficher un « Joueur ». Solution : ajoute « method(string) toString() » à « Joueur ».
    method(int) retour() { } //! « retour » peut se terminer sans renvoyer de « int ». Solution : ajoute un « return » sur ce chemin.
}
method(T) grand<T>(a: T, b: T) { return if (a > b) a else b; } //! « > » ne s'applique pas à un « string » et un « string ». Solution : pour ranger des textes dans l'ordre, mets-les dans un tableau, et utilise « sort() ».
method(int) longueur<T>(x: T) { return x.length; } //! « int » n'a pas de champs.
method cree<T>(x: T) { let y = T { }; let z = T(); println(T); T.zut(); } //! « T » n'a pas de constructeur. Solution : écris « T { } ». | « T » est un type, pas une valeur. | « T » est un type, pas une valeur. | « Pile » n'a pas de membre « static » « zut ». | « T » est ici « int », qui ne se crée pas avec des accolades.
method jamais<T>(x: T) { let a: T[] = x; zut(); x.foo(); } //! Je ne connais pas la méthode « zut ».
method(T) rien<T>() { return null; } //! Pour la valeur renvoyée, j'attendais un « int », et tu donnes null. Solution : pour accepter null, déclare le type « int? ».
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
