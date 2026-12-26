// Les cartes que tient un joueur, et ce qu'elles valent.
import cartes;

class Main {
    let cartes: Carte[] = [];

    method prend(carte: Carte) { cartes.push(carte); }

    // Une figure vaut 10. Un as vaut 11, ou 1 quand 11 ferait dépasser 21.
    method(int) points() {
        let total = cartes.map(c => min(c.rang, 10)).sum();
        let aUnAs = cartes.any(c => c.rang == 1);
        return if (aUnAs && total <= 11) total + 10 else total;
    }

    method(string) toString() { return "${cartes.map(c => "${c}").join(" ")} (${points()})"; }
}

private method(int) valeurDe(rangs: int[]) {
    let main = Main { };
    for (let rang in rangs) { main.prend(Carte { rang: rang, couleur: Couleur.Cœur }); }
    return main.points();
}

test "compte les points" {
    check(valeurDe([2, 9]) == 11);
    check(valeurDe([12, 13]) == 20);
}

test "choisit ce que vaut l'as" {
    check(valeurDe([1, 13]) == 21);
    check(valeurDe([1, 5, 13]) == 16);
    check(valeurDe([1, 1]) == 12);
}
