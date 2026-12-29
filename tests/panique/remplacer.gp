method main() {
    let vide = "";
    println("abc".replace("d", vide));
    println("abc".replace(vide, "-")); //! remplacer.gp:4:13 « replace » ne peut pas remplacer un texte vide.
}
