extern "compteur.c" {
    private method(int) suivant();
    public struct Forme { cote: int; }
    method(Forme) agrandir(f: Forme);
    private struct Interne { cote: int; }
    private let INTERNE: Interne;
}

method(int) interne() { return INTERNE.cote; }

struct Carre {
    cote: int;
    method(int) aire() { return cote * cote; }
}

method(int) deux() { return suivant() + suivant(); }
