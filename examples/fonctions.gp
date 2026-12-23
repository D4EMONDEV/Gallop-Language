// Des fonctions rangées dans des variables, des paramètres, des dictionnaires et des objets.

method(int[]) garde(nombres: int[], convient: (int) => bool) {
    let gardes: int[] = [];
    for (let n in nombres) {
        if (convient(n)) { gardes.push(n); }
    }
    return gardes;
}

method(bool) estPair(n: int) {
    return n % 2 == 0;
}

// Renvoie une fonction, qui se souvient de son propre compte.
method(() => int) compteur() {
    var compte = 0;
    return () => {
        compte += 1;
        return compte;
    };
}

class Bouton {
    let titre: string;
    let clic: () => void;
}

method montre(nombres: int[]) {
    println(nombres.map(n => string(n)).join(" "));
}

method main() {
    let nombres = [1, 2, 3, 4, 5, 6];
    montre(garde(nombres, n => n > 4)); // écrite sur place
    montre(garde(nombres, estPair));    // une méthode, par son nom

    let calculs: ((double, double) => double)[string] = [
        "+": (a, b) => a + b,
        "-": (a, b) => a - b,
        "x": (a, b) => a * b
    ];
    for (let signe, calcul in calculs) {
        println("7 ${signe} 2 = ${calcul(7, 2)}");
    }

    let suivant = compteur();
    suivant();
    suivant();
    println("Compteur : ${suivant()}");

    var score = 0;
    let boutons = [
        Bouton { titre: "Gagner", clic: () => { score += 10; } },
        Bouton { titre: "Perdre", clic: () => { score -= 3; } }
    ];
    for (let bouton in boutons) {
        bouton.clic();
        println("${bouton.titre} : ${score}");
    }
}
