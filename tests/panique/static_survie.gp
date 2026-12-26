class Porte { //! un objet « Porte » est encore utilisé après son destructeur
    static var derniere: Porte? = null;
    destructor() { derniere = this; }
}
method main() { Porte.derniere = Porte { }; }
