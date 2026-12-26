// Une balle rebondit dans une boîte. Montre les méthodes de struct : certaines lisent, d'autres modifient.

struct Vecteur {
    x: int;
    y: int;

    // Lit : peut s'appeler sur n'importe quel vecteur.
    method(string) toString() { return "(${x} ; ${y})"; }

    // Modifie : seulement sur un vecteur que l'on a le droit de changer.
    method ajoute(v: Vecteur) {
        x += v.x;
        y += v.y;
    }

    // Laisse ce vecteur tel quel et en renvoie un autre.
    method(Vecteur) plus(v: Vecteur) {
        var somme = this;
        somme.ajoute(v);
        return somme;
    }
}

struct Balle {
    position: Vecteur;
    vitesse: Vecteur;
    rebonds: int = 0;

    method avance(largeur: int, hauteur: int) {
        let suite = position.plus(vitesse);
        if (suite.x < 0 || suite.x >= largeur) { vitesse.x = -vitesse.x; rebonds++; }
        if (suite.y < 0 || suite.y >= hauteur) { vitesse.y = -vitesse.y; rebonds++; }
        position.ajoute(vitesse);
    }
}

method main() {
    let largeur = 30;
    let hauteur = 7;
    var balle = Balle { position: Vecteur { x: 2, y: 1 }, vitesse: Vecteur { x: 1, y: 1 } };
    let depart = balle; // une copie : elle ne bougera pas

    let passages: Vecteur[] = [];
    for (let i in 0..<60) {
        passages.push(balle.position);
        balle.avance(largeur, hauteur);
    }

    for (let y in 0..<hauteur) {
        var ligne = "";
        for (let x in 0..<largeur) {
            let ici = Vecteur { x: x, y: y };
            ligne += if (ici == balle.position) "O" else if (passages.contains(ici)) "." else " ";
        }
        println("|${ligne}|");
    }
    println("De ${depart.position} à ${balle.position} en ${balle.rebonds} rebonds");
}
