// Un feu tricolore et une calculette. Montre les méthodes d'enum : chaque valeur sait répondre pour elle-même.

enum Feu {
    Vert, Orange, Rouge

    method(Feu) suivant() {
        return match (this) {
            Vert => Feu.Orange;
            Orange => Feu.Rouge;
            Rouge => Feu.Vert;
        };
    }

    method(int) duree() { return match (this) { Vert => 4; Orange => 1; Rouge => 3; }; }
    method(bool) laissePasser() { return this != Feu.Rouge; }
}

// Un calcul est un nombre, ou deux calculs réunis par une opération.
enum Calcul {
    Nombre(valeur: int),
    Somme(gauche: Calcul, droite: Calcul),
    Produit(gauche: Calcul, droite: Calcul),

    method(int) resultat() {
        return match (this) {
            Nombre(n) => n;
            Somme(a, b) => a.resultat() + b.resultat();
            Produit(a, b) => a.resultat() * b.resultat();
        };
    }

    method(string) toString() {
        return match (this) {
            Nombre(n) => "${n}";
            Somme(a, b) => "(${a} + ${b})";
            Produit(a, b) => "${a} x ${b}";
        };
    }

    method(Calcul) fois(n: int) { return Calcul.Produit(this, Calcul.Nombre(n)); }
}

method main() {
    var feu = Feu.Vert;
    var instant = 0;
    while (instant < 12) {
        println("${instant} s : ${feu}, " + (if (feu.laissePasser()) "on passe" else "on attend"));
        instant += feu.duree();
        feu = feu.suivant();
    }

    let calcul = Calcul.Somme(Calcul.Nombre(2), Calcul.Nombre(3)).fois(4);
    println("${calcul} = ${calcul.resultat()}");
}
