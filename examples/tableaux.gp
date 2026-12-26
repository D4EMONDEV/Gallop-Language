// Les tableaux : extensibles, partagés, parcourus avec for ... in.

class Player {
    let name: string;
    var health: int;

    constructor(name: string, health: int) {
        this.name = name;
        this.health = health;
    }
}

method(int) total(values: int[]) {
    var sum = 0;
    for (let value in values) {
        sum += value;
    }
    return sum;
}

// Crible d'Ératosthène.
method(int[]) primes(limit: int) {
    var composite: bool[] = [];
    for (let i in 0..limit) {
        composite.push(false);
    }
    let found: int[] = [];
    for (let i in 2..limit) {
        if (composite[i]) {
            continue;
        }
        found.push(i);
        for (var j = i * i; j <= limit; j += i) {
            composite[j] = true;
        }
    }
    return found;
}

method main() {
    let scores = [10, 20, 30];
    scores.push(40);
    scores[0] = 15;
    println("${scores.length} scores, total ${total(scores)}, dernier ${scores.pop()}");

    // Un tableau est partagé, comme un objet ; copy() en crée un autre.
    let same = scores;
    let other = scores.copy();
    same.push(99);
    println("scores : ${scores.length}, copie : ${other.length}");

    // pushAll ajoute tout un tableau, ou une suite, au même ; « + » en fait un nouveau.
    other.pushAll([50, 60]);
    println("${other}, puis ${[0] + other + [100]}");
    println([[1, 2], [3], []].flatten());

    let team = [Player("Épona", 100), Player("Jolly", 80)];
    for (let player in team) {
        player.health -= 30;
        println("${player.name} : ${player.health} PV");
    }

    for (let p in primes(50)) {
        printf("${p} ");
    }
    println();
}
