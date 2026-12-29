class Porte { //! static_survie.gp:3:5 Un objet « Porte » sert encore après son destructeur.
    static var derniere: Porte? = null;
    destructor() { derniere = this; }
}
method main() { Porte.derniere = Porte { }; }
