//! exception.gp:12:13 Personne n'attrape cette erreur : SoldeInsuffisant { manque: 5 }
exception SoldeInsuffisant { manque: int; }

class Compte {
    var solde: int = 0;
}

method retirer(c: Compte, somme: int) {
    try {
        if (somme > c.solde) {
            // La ligne montrée est celle du premier « throw ».
            throw SoldeInsuffisant { manque: somme - c.solde };
        }
    } catch (e: SoldeInsuffisant) {
        throw e;
    }
}

method main() {
    try { retirer(Compte { }, 5); } catch (e) { throw e; }
}
