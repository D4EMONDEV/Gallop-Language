// wrap ne laisse passer que les calculs écrits entre ses parenthèses, fonctions comprises ; pas ceux des méthodes appelées.
method(int) double_(n: int) { return n * 2; } //! trop_grand_lambda.gp:2:38 9223372036854775807 * 2 est trop grand pour un « int ».
method main() {
    let t = [1, 9223372036854775807];
    println(wrap(t.map(x => x * 2)[1]));
    println(wrap(double_(t[0]) + t[1]));
    println(wrap(double_(t[1])));
}
