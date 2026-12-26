// Le ticket de caisse d'une boulangerie, en colonnes : gallop run examples/ticket.gp
// Montre l'alignement : alignLeft, alignRight et alignCenter, avec des espaces, des points ou des zéros.

let LARGEUR = 32;
let PRIX = 9;           // place pour un prix, à droite

struct Ligne {
    nom: string;
    nombre: int;
    centimes: int;      // le prix d'un seul

    method(int) total() { return nombre * centimes; }
}

// 1250 -> 12,50 €
method(string) enEuros(centimes: int) {
    return "${centimes / 100},${(centimes % 100).alignRight(2, '0')} €";
}

method trait() { println("".alignLeft(LARGEUR, '-')); }

method main() {
    let lignes = [
        Ligne { nom: "Baguette", nombre: 2, centimes: 115 },
        Ligne { nom: "Pain au chocolat", nombre: 4, centimes: 130 },
        Ligne { nom: "Tarte aux pommes", nombre: 1, centimes: 1450 },
        Ligne { nom: "Café", nombre: 12, centimes: 90 }
    ];
    println("AU BON GALOP".alignCenter(LARGEUR));
    println("Ticket n° ${7.alignRight(4, '0')}".alignCenter(LARGEUR));
    trait();
    for (let ligne in lignes) {
        let nom = ligne.nom.alignLeft(LARGEUR - PRIX - 3, '.');
        println("${ligne.nombre.alignRight(2)} ${nom}${enEuros(ligne.total()).alignRight(PRIX)}");
    }
    trait();
    let total = enEuros(lignes.map(ligne => ligne.total()).sum());
    println("TOTAL${total.alignRight(LARGEUR - 5)}");
}
