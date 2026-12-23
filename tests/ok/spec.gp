// Les exemples de la spécification 0.1.
method(int) addition(a: int, b: int) {
    return a + b;
}

method(float) addition(a: float, b: float) {
    return a + b;
}

method(int) getAge() {
    return 18;
}

method(string) getName() {
    return "Gallop";
}

method(bool) isAlive() {
    return true;
}

method(void) sayHello() {
    printf("Hello!");
}

method(int) multiply(a: int, b: int) {
    return a * b;
}

class Player {
    let name: string;
    var health: int;

    method takeDamage(amount: int) {
        health -= amount;
    }
}

struct Vector2 {
    x: float;
    y: float;
}

method(void) main() {
    sayHello();
    printf("\n");
    println("${getAge()} ${getName()} ${isAlive()} ${multiply(6, 7)}");
    let name = "Gallop";
    var age = 18;

    age = 19;
    println("${name} ${age}");
    printf("Resultat : ${addition(10, 5)}");
    println();
    println("${addition(1.5, 2.0)}");
    let player = Player { name: "Epona", health: 100 };
    player.takeDamage(30);
    println("${player.name} ${player.health}");
    let position = Vector2 {
        x: 10.0,
        y: 20.0
    };

    printf("X: ${position.x}");
    printf("Y: ${position.y}");
    println();
}
