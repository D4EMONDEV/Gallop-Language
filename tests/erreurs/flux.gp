method(int) a(b: bool) {
    if (b) { return 1; }
} //! peut se terminer sans renvoyer

method(int) b() {
    while (true) { break; }
} //! peut se terminer sans renvoyer

method(int) c() { while (true) {} }

method(int) d() {
    return; //! doit renvoyer une valeur
}

method e() {
    return 1; //! ne déclare aucun type de retour
}

method main() {
    break; //! hors d'une boucle
    continue; //! hors d'une boucle | ce code ne sera jamais exécuté
    this.x = 1; //! « this » n'existe que
}
