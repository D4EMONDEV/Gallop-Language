method(int) a(b: bool) {
    if (b) { return 1; }
} //! « a » peut se terminer sans renvoyer de « int ». Solution : ajoute un « return » sur ce chemin.

method(int) b() {
    while (true) { break; }
} //! « b » peut se terminer sans renvoyer de « int ». Solution : ajoute un « return » sur ce chemin.

method(int) c() { while (true) {} }

method(int) d() {
    return; //! « d » doit renvoyer un « int ». Solution : écris « return valeur; ».
}

method e() {
    return 1; //! « e » ne dit pas qu'elle renvoie une valeur. Solution : écris « method(TYPE) e(...) ».
}

method main() {
    break; //! « break » ne s'écrit que dans une boucle.
    continue; //! Ce code ne sera jamais exécuté. | « continue » ne s'écrit que dans une boucle.
    this.x = 1; //! « this » n'existe que dans les méthodes d'un type.
}
