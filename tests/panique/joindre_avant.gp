method main() {
    let t = [1, 2];
    let place = -1;
    t.insertAll(place, []); //! joindre_avant.gp:4:5 Rien ne peut s'ajouter à la place -1 : le tableau a 2 éléments, et la dernière place libre est 2.
}
