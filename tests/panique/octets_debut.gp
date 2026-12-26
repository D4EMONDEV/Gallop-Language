method main() {
    let debut = 3 - 4;
    println((readBytes("/dev/null", debut, 1) ?? []).length); //! « readBytes » ne peut pas commencer avant le début du fichier
}
