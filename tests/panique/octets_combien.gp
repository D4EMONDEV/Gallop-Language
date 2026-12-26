method main() {
    let nombre = 3 - 4;
    println((readBytes("/dev/null", 0, nombre) ?? []).length); //! « readBytes » ne peut pas lire un nombre négatif d'octets
}
