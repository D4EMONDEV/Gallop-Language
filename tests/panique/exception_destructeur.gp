exception Panne { }
class Boite {
    destructor() { throw Panne { }; } //! dans le destructeur de « Boite » :
}

method main() {
    try {
        let b = Boite { };
        throw Panne { };
    } catch (e) { println("jamais"); }
}
