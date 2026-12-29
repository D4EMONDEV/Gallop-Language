// Un arrêt dans une méthode générique donne sa place dans le fichier.
class Pile<T> { var t: T[] = []; method(T) dessus() { return t[t.length - 1]; } } //! generiques.gp:2:62 La place -1 n'existe pas : le tableau est vide.
method main() { println(Pile<string> { }.dessus()); }
