// Trier trois millions d'entiers, puis cinq cent mille objets par leur score.
class Joueur {
    let nom: string;
    let score: int;
}

method main() {
    var x = 42;
    let nombres: int[] = [];
    for (let i in 1..3000000) {
        x = x * 16807 % 2147483647;
        nombres.push(x);
    }
    nombres.sort();
    let joueurs: Joueur[] = [];
    for (let i in 1..500000) {
        x = x * 16807 % 2147483647;
        joueurs.push(Joueur { nom: "j", score: x % 100000 });
    }
    joueurs.sortBy(j => j.score);
    println("${nombres[0]} ${nombres[1500000]} ${joueurs[250000].score}");
}
