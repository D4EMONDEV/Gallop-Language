class Fantome {
    static var dernier: Fantome? = null; //! les destructeurs rangent sans fin de nouveaux objets dans les champs « static »
    static var fini: bool = false;
    destructor() { if (fini) { dernier = Fantome { }; } }
}
class Autre { static var objet: Fantome? = null; }
method main() {
    Autre.objet = Fantome { };
    Fantome.fini = true;
    println("fin de main");
}
