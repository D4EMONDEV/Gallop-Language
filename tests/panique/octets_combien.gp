method main() {
    let nombre = 3 - 4;
    println((readBytes("/dev/null", 0, nombre) ?? []).length); //! octets_combien.gp:3:14 « readBytes » ne peut pas lire -1 octets.
}
