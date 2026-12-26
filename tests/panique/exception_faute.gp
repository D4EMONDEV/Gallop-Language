// Une faute du programme n'est pas une exception : elle ne s'attrape pas.
method main() {
    let t = [1, 2];
    try { println(t[t.length]); } catch (e) { println("jamais"); } finally { println("jamais"); } //! indice 2 hors limites
}
