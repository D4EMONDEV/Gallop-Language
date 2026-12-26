// À la fin de main, ce que gardent les champs « static » disparaît, du dernier champ déclaré au premier. Les destructeurs
// peuvent encore se servir de tous ces champs.
class Porte {
    let nom: string;
    var suivante: Porte? = null;
    constructor(nom: string) { this.nom = nom; Journal.ouvertes++; }
    destructor() {
        Journal.ouvertes--;
        Journal.lignes.push(nom);
        println("ferme ${nom}, reste ${Journal.ouvertes}, vue ${Journal.lignes.length}, ${Journal.titre}, "
            + "${Maison.toutes.length} rangées, entrée ${if (Maison.entree != null) "là" else "partie"}, "
            + "${if (Maison.vue != null) "vue" else "pas vue"}");
        if (nom == "cave") { Maison.toutes.push(Porte("oubliette")); }      // rangée pendant la fin : elle disparaît aussi
        if (nom == "oubliette") { Maison.entree = Porte("trappe"); }
    }
}

struct Couloir { gauche: Porte; droite: Porte; }
enum Lieu { Rue, Piece(porte: Porte) }

class Maison {
    static weak var vue: Porte? = null;
    static var entree: Porte? = null;
    static var toutes: Porte[] = [];
    static var parNom: Porte[string] = [];
    static var couloir: Couloir? = null;
    static var lieu: Lieu = Lieu.Rue;
    static var paire: Porte?[2] = [null, null];
    static var quandFini: (() => string)? = null;
    static weak var derniere: Porte?;               // ne garde rien : la porte qu'il voit reste ouverte
}

// Chaque objet en range un autre : on vide les champs autant de fois qu'il le faut.
class Echo {
    static var suivant: Echo? = null;
    let reste: int;
    destructor() { if (reste > 0) { Echo.suivant = Echo { reste: reste - 1 }; } else { println("dernier écho"); } }
}

class Journal {
    static var lignes: string[] = [];
    static var ouvertes: int = 0;
    static var titre: string = "journal";
}

method(int) main() {
    Maison.entree = Porte("entrée");
    Maison.vue = Maison.entree;
    Maison.toutes.push(Porte("cave"));
    Maison.toutes.push(Porte("grenier"));
    Maison.parNom["a"] = Porte("a");
    Maison.parNom["b"] = Porte("b");
    Maison.couloir = Couloir { gauche: Porte("gauche"), droite: Porte("droite") };
    Maison.lieu = Lieu.Piece(Porte("salon"));
    Maison.paire[1] = Porte("jumelle");
    let gardee = Porte("gardée");
    Maison.quandFini = () => gardee.nom;
    Maison.derniere = Maison.entree;
    Echo.suivant = Echo { reste: 500 };
    Journal.titre = "fin";
    let locale = Porte("locale");
    println("fin de main, ${Journal.ouvertes} ouvertes");
    return 0;
}
