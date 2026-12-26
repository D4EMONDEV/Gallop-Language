method main() {
    let vide = "";
    println("abc".replace("d", vide));
    println("abc".replace(vide, "-")); //! « replace » cherche un texte vide
}
