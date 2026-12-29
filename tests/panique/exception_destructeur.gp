exception Panne { }
class Boite {
    destructor() { throw Panne { }; } //! exception_destructeur.gp:3:20 Personne n'attrape cette erreur, lancée dans le destructeur de « Boite » : Panne { }
}

method main() {
    try {
        let b = Boite { };
        throw Panne { };
    } catch (e) { println("jamais"); }
}
