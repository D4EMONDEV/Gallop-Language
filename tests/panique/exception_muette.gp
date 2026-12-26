// Son « toString » lance lui-même une erreur : on montre au moins son nom.
exception Panne { method(string) toString() { throw Panne { }; } }

method main() {
    throw Panne { }; //! Panne
}
