method main() {
    let debut = 3 - 4;
    println((readBytes("/dev/null", debut, 1) ?? []).length); //! octets_debut.gp:3:14 « readBytes » ne peut pas commencer à la place -1, avant le début du fichier.
}
