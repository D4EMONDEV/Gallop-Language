// Les fonctions de calcul, et PI.
let TOUR = 2 * PI;
let QUART: float = PI / 4;
let ANGLES: double[3] = [0.0, PI / 2, PI];

class Compteur { var n: int = 0; method(int) suivant() { n++; return n; } }

struct Point {
    x: double;
    y: double;
    method(double) norme() { return sqrt(x * x + y * y); }
}

method entiers() {
    println("${abs(-3)} ${abs(3)} ${abs(0)} ${abs(-9223372036854775807)} ${wrap(abs(-9223372036854775807 - 1))}");
    println("${min(2, 5)} ${min(5, 2)} ${max(2, 5)} ${max(5, 2)} ${max(-1, -1)}");
    println("${pow(2, 10)} ${pow(-3, 3)} ${pow(7, 0)} ${pow(0, 0)} ${pow(0, 5)} ${pow(1, 9223372036854775807)} ${pow(-2, 63)}");
    println("${wrap(pow(3, 41))} ${wrap(3 * pow(3, 40))}");         // déborde comme une multiplication
    var vie = 10;
    for (let i in 1..4) { vie = max(0, vie - 3); printf("${vie} "); }
    println();
}

method virgules() {
    println("${sqrt(2)} ${sqrt(6.25)} ${sqrt(-1.0)} ${abs(-2.5)} ${abs(-0.0)}");
    println("${min(1, 2.5)} ${max(1, 2.5)} ${min(0.5, 2)} ${max(-0.5, -0.25)}");
    println("${pow(2.0, 0.5)} ${pow(2, 0.5)} ${pow(2.0, -1)} ${pow(1.05, 10)}");
    println("${exp(0)} ${log(exp(1))} ${log10(1000)} ${log(0)} ${log(-1)}");
    println("${sin(0)} ${cos(0)} ${tan(0)} ${sin(PI / 2)} ${cos(PI)}");
    println("${asin(1) == PI / 2} ${acos(-1) == PI} ${atan(1) * 4 == PI} ${atan2(1, -1) == PI * 3 / 4} ${atan2(-1, 0) == -PI / 2}");
    println("${TOUR} ${QUART} ${ANGLES} ${PI}");
    println(Point { x: 3.0, y: 4.0 }.norme());
}

method arrondis() {
    for (let x in [3.7, 3.2, 2.5, 3.5, -2.5, -3.2, -3.7, 0.49999999999999994, -0.3, 1e300, -1e300, 0.0 / 0.0]) {
        println("${x} : ${round(x)} ${floor(x)} ${ceil(x)}");
    }
    let notes = [5, 8, 9];
    println(notes[round(notes.length / 2.0) - 1]);
    let f: float = 2.5;
    println("${round(f)} ${floor(f)} ${ceil(f)}");
}

// Un float reste un float, sauf pour les fonctions qui calculent avec des double.
method simples(f: float, n: int) {
    let a: float = min(f, 0.1);
    let b: float = max(n, f);
    let c: float = abs(-f);
    println("${a} ${b} ${c} ${max(f, 0.3)} ${sqrt(f)} ${pow(f, 2)} ${min(f, double(n))}");
}

method tableaux() {
    let notes = [12, 17, 9];
    println("${notes.sum()} ${notes.min() ?? 0} ${notes.max() ?? 0}");
    let pire = notes.min();
    if (pire != null) { println("La pire : ${pire + 1}"); }
    let vide: int[] = [];
    println("${vide.sum()} ${vide.min() == null} ${vide.max() ?? -1}");
    let prix = [0.5, -1.25, 3.0];
    println("${prix.sum()} ${prix.min()!} ${prix.max()!}");
    let rien: double[] = [];
    println(rien.sum());
    let légers: float[3] = [0.1, 0.2, 0.3];
    println("${légers.sum()} ${légers.min()!} ${légers.max()!}");
    let grille: int[3][2] = [[1, 2], [3, 4], [5, 6]];
    println("${grille[1].sum()} ${grille.map(l => l.sum()).max()!}");
    println(["un", "trois", "six"].map(m => m.length).max() ?? 0);
    let stock: int[string] = ["clou": 4, "vis": 6];
    println(stock.values().sum());
    println([1.0, 0.0 / 0.0, 2.0].max()!);              // nan l'emporte
    println([0.0 / 0.0, 1.0].min()!);
    println([1.0, 0.0 / 0.0].min()!);
    println("${min(0.0, -0.0)} ${min(-0.0, 0.0)} ${max(0.0, -0.0)} ${max(-0.0, 0.0)} ${[0.0, -0.0].max()!} ${[-0.0, 0.0].min()!}");
    println("${min(0.0 / 0.0, 1.0)} ${min(1.0, 0.0 / 0.0)} ${max(0.0 / 0.0, 1.0)} ${max(1.0, 0.0 / 0.0)}");
}

// Chaque argument est calculé une fois, de gauche à droite.
method ordre() {
    let c = Compteur { };
    println("${max(c.suivant(), c.suivant())} ${min(c.suivant(), c.suivant())} ${pow(c.suivant(), 2)} ${c.n}");
    var x = 2;
    let change = () => { x = 10; return 3; };
    println("${pow(x, change())} ${x}");
    if (c.n > 100 && sqrt(c.suivant()) > 0) { println("jamais"); }
    println(c.n);
}

method main() {
    entiers();
    virgules();
    arrondis();
    simples(2.5, 4);
    tableaux();
    ordre();
}
