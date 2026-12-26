// Un arrêt dans une méthode générique donne sa place dans le fichier.
class Pile<T> { var t: T[] = []; method(T) dessus() { return t[t.length - 1]; } } //! indice -1 hors limites
method main() { println(Pile<string> { }.dessus()); }
