extern "annonces.c" {
    method(int) inconnue(a: int); //!
    method(int) dec(a: int); //! dec ne renvoie pas un entier
    method(double) dec(); //!
    method(int) mk(); //! mk ne renvoie pas un entier
    method(int) rien(); //!
    class Win;
    class Img;
    method(Img?) mk2(); //! mk2 ne renvoie pas l'adresse d'un Img
    method on(w: Img); //!
    method ints(t: int[]); //!
    method cb(f: (int) => int); //!
    let ABSENT: int; //!
    let NOMBRE: string; //! NOMBRE n'est pas un texte
}

method main() { println("jamais"); }
