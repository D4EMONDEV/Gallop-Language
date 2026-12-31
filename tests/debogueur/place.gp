// Une méthode dont les variables prennent plusieurs pages de mémoire.
method(int) petite(n: int) {
    return n * 2; // dedans
}

method(int) grande(n: int) {
    var cases = [0; 3000];
    cases[2999] = n; // rempli
    let fois = petite(cases[2999]);
    return cases[0] + fois; // calculé
}

method main() {
    println(grande(21));
}
