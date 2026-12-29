// Une faute du programme n'est pas une exception : elle ne s'attrape pas.
method main() {
    let t = [1, 2];
    try { println(t[t.length]); } catch (e) { println("jamais"); } finally { println("jamais"); } //! exception_faute.gp:4:19 La place 2 n'existe pas : le tableau a 2 éléments, de 0 à 1.
}
