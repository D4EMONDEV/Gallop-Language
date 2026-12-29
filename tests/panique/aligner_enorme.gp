method main() {
    let largeur = 9223372036854775807;
    println("a".alignRight(largeur, '🐎').length); //! Il n'y a plus assez de mémoire.
}
