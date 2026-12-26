// Une tombola, où les billets se numérotent tout seuls. Montre les membres « static », qui appartiennent au type et non à
// chacun de ses objets : des constantes, une liste commune, et des méthodes qui s'appellent sans objet.

class Billet {
    static let PRIX = 2;
    static let MAX = 6;
    private static var vendus: Billet[] = [];   // commun à tous les billets

    let nom: string;
    let numero: int = vendus.length + 1;        // chaque billet a le sien

    private constructor(nom: string) { this.nom = nom; }

    // La seule façon d'obtenir un billet ; null quand tout est vendu.
    static method(Billet?) achete(nom: string) {
        if (vendus.length == MAX) { return null; }
        let billet = Billet(nom);
        vendus.push(billet);
        return billet;
    }

    static method(int) recette() { return vendus.length * PRIX; }
    static method(Billet) tire() { return vendus.pick(); }

    method(string) toString() { return "n° ${numero}, ${nom}"; }
}

// La caisse reste ouverte jusqu'à la fin du programme : les champs « static » disparaissent après « main ».
class Caisse {
    static var ouverte: Caisse? = null;
    destructor() { println("La caisse ferme avec ${Billet.recette()} euros."); }
}

method main(args: string[]) {
    if (args.length > 0 && let graine = args[0].toInt()) { seedRandom(graine); }    // avec un nombre, le gagnant est toujours le même
    Caisse.ouverte = Caisse { };
    println("Le billet coûte ${Billet.PRIX} euros.");
    for (let nom in ["Zoé", "Luc", "Ana", "Tom", "Léa", "Max", "Bob"]) {
        println(if (let billet = Billet.achete(nom)) "${billet}" else "Désolé ${nom}, les ${Billet.MAX} billets sont vendus.");
    }
    println("Le gagnant est le ${Billet.tire()} !");
}
