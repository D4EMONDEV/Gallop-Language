// Ce qu'est une maison : des murs, des portes et des fenêtres, des pièces et des meubles. Les longueurs sont en centimètres, x va vers la droite et y
// vers le bas, comme sur la feuille.

// Un endroit du plan.
struct Endroit {
    x: int;
    y: int;

    method(double) loinDe(e: Endroit) { return hypot(e.x - x, e.y - y); }
    method(Endroit) plus(dx: int, dy: int) { return Endroit { x: x + dx, y: y + dy }; }
}

private method(double) hypot(a: double, b: double) { return sqrt(a * a + b * b); }

enum Genre { Porte, Fenetre, Baie }     // une baie est une fenêtre qui descend jusqu'au sol

// Une porte ou une fenêtre, dans un mur.
struct Ouverture {
    genre: Genre;
    place: int;                 // du début du mur au milieu de l'ouverture
    largeur: int;
    autreCote: bool = false;    // une porte s'ouvre de l'autre côté du mur
    autreSens: bool = false;    // et ses gonds sont à l'autre bout

    method(int) bas() { return if (genre is Fenetre) 95 else 0; }
    method(int) haut() { return if (genre is Porte) 204 else 215; }
}

method(int) largeurHabituelle(g: Genre) { return match (g) { Porte => 83; Fenetre => 120; Baie => 180; }; }
method(string) nomDuGenre(g: Genre) { return match (g) { Porte => "Porte"; Fenetre => "Fenêtre"; Baie => "Baie vitrée"; }; }

struct Mur {
    a: Endroit;
    b: Endroit;
    ouvertures: Ouverture[] = [];

    method(double) longueur() { return a.loinDe(b); }
}

struct Meuble {
    sorte: string;              // son nom dans le catalogue
    x: int;                     // son milieu
    y: int;
    angle: int = 0;             // en degrés, dans le sens d'une montre
    largeur: int;
    profondeur: int;
    hauteur: int;
    couleur: int = 0;           // son rang parmi celles qu'on lui propose
}

enum Sol { Parquet, Carrelage, Moquette, Beton }

method(string) nomDuSol(s: Sol) { return match (s) { Parquet => "Parquet"; Carrelage => "Carrelage"; Moquette => "Moquette"; Beton => "Béton"; }; }

// Ce que l'on a dit d'une pièce. Ses murs, eux, se retrouvent sur le plan : ce sont ceux qui entourent cet endroit.
struct Piece {
    la: Endroit;
    nom: string;
    sol: Sol = Sol.Parquet;
    teinte: int = 0;            // le rang de la couleur de ses murs
}

let VERSION = 1;

struct Maison {
    version: int = VERSION;
    nom: string = "Ma maison";
    ville: string = "Paris";
    nord: int = 0;              // où est le nord, en degrés, dans le sens d'une montre : 0 en haut de la feuille, 90 à droite
    hauteur: int = 250;         // sous le plafond
    murs: Mur[] = [];
    meubles: Meuble[] = [];
    pieces: Piece[] = [];
}

// La même, dont rien n'est partagé.
method(Maison) Maison.copie() { return fromJson<Maison>(toJson(this)); }

// Les couleurs des murs, et leur nom.
let TEINTES = ["Blanc", "Crème", "Sable", "Sauge", "Bleu gris", "Terre cuite", "Bleu nuit"];
method(Color) teinte(rang: int) {
    return match (rang) {
        1 => rgb(243, 234, 214); 2 => rgb(222, 203, 172); 3 => rgb(176, 192, 168); 4 => rgb(168, 184, 200); 5 => rgb(205, 134, 104); 6 => rgb(58, 74, 104);
        else => rgb(244, 243, 240);
    };
}

// 1,20 m ou 95 cm.
method(string) enMetres(cm: double) { return "${enChiffres(cm / 100)} m"; }
// Deux chiffres après la virgule.
method(string) enChiffres(n: double) {
    let c = round(abs(n) * 100);
    return "${if (n < 0 && c > 0) "-" else ""}${c / 100},${(c % 100).alignRight(2, '0')}";
}
