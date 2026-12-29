// Son « toString » lance lui-même une erreur : on montre au moins son nom.
exception Panne { method(string) toString() { throw Panne { }; } }

method main() {
    throw Panne { }; //! exception_muette.gp:5:5 Personne n'attrape cette erreur : Panne
}
