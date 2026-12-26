extern "annonces.c" {
    class Inconnu; //!
    struct Rect {
        x: int;
        z: int; //!
        y: string; //! y n'est pas un texte
        t: double[3]; //! t n'a pas 3 elements en C
    }
    method(string) dec(a: int); //! dec ne renvoie pas un texte
    method(Rect?) rect(); //! rect ne renvoie pas l'adresse d'un Rect
    method(bool) mk(); //! mk ne renvoie pas un nombre
}

method main() { println("jamais"); }
