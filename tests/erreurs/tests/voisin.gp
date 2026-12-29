// Les tests des fichiers importés sont vérifiés aussi. Celui qui a sa propre méthode « check » n'a pas l'autre.
private method check(nom: string, ok: bool) { println("${nom} : ${ok}"); }
test "null" { check("le sien", true); check(true); } //! « check(string, bool) » attend 2 arguments, et tu en donnes 1.
