// Tour d'horizon de Gallop 0.1.

struct Vector2 {
    x: float;
    y: float;
}

class Player {
    let name: string;
    var health: int;
    var position: Vector2 = Vector2 { x: 0.0, y: 0.0 };

    constructor(name: string, level: int) {
        this.name = name;
        health = 100 + level * 10;
    }

    method takeDamage(amount: int) {
        health -= amount;
        if (health < 0) {
            health = 0;
        }
    }

    method(bool) isAlive() {
        return health > 0;
    }
}

// Surcharge : le compilateur choisit d'après les types.
method(int) addition(a: int, b: int) {
    return a + b;
}

method(float) addition(a: float, b: float) {
    return a + b;
}

method main() {
    println("Résultat : ${addition(10, 5)} et ${addition(1.5, 2.25)}");

    // Une struct est une valeur : l'affectation la copie.
    let depart = Vector2 { x: 10.0, y: 20.0 };
    var copie = depart;
    copie.x += 5.0;
    println("depart.x = ${depart.x}, copie.x = ${copie.x}");

    // Une classe est un objet partagé : les deux variables désignent le même.
    let hero = Player("Épona", 2);
    let meme = hero;
    meme.takeDamage(30);
    println("${hero.name} : ${hero.health} PV");

    for (var i = 0; i < 3 && hero.isAlive(); i++) {
        hero.takeDamage(25);
        println("  coup ${i + 1} -> ${hero.health} PV");
    }
    println("En vie ? ${hero.isAlive()}");
}
