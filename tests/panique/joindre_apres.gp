method main() {
    let t = [1, 2];
    t.insertAll(2, [3]);
    println(t);
    t.insertAll(4, [5]); //! joindre_apres.gp:5:5 Rien ne peut s'ajouter à la place 4 : le tableau a 3 éléments, et la dernière place libre est 3.
}
