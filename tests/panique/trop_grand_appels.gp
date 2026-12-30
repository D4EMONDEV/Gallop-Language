// Ces additions ne se font pas dans l'ordre où elles sont écrites : voir m_recursion.gp. Un résultat qui tient dans un int reste juste, même si la
// somme passe un moment au-delà. La marque s'arrête à l'endroit : la phrase nomme les deux nombres avec --debug, où rien ne change de place.
method(int) somme(n: int, pas: int) {
    if (n == 0) { return 0; }
    return pas + somme(n - 1, pas); //! trop_grand_appels.gp:5:12
}
method(int) dents(n: int) {
    if (n == 0) { return 0; }
    return (if (n % 2 == 0) 9223372036854775807 else -9223372036854775807) + dents(n - 1);
}
method main() {
    println(dents(10));
    println(dents(11));
    println(somme(1000, 9223372036854775));
    println(somme(1000, -9223372036854775));
    println(somme(1001, 9223372036854775));
}
