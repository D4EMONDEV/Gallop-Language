method main() {
    let t = [1, 2];
    t.insertAll(2, [3]);
    println(t);
    t.insertAll(4, [5]); //! indice 4 hors limites (longueur 3)
}
