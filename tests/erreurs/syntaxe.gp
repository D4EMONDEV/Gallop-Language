interface Couleur { } //! « interface » est réservé
method(int) f(int a) { return 1; } //! un paramètre s'écrit « a: int »

struct S {
    var x: int; //! sans « var »
    y: int;
}

class C {
    x: int; //! « let », « var », « method » ou « constructor » attendu
    private var y: int; //! il n'existe pas encore pour les membres d'une classe
    let z: int;
}

method main() {
    let x = 5 //! « ; » attendu à la fin de l'instruction
    let y = ; //! expression attendue
    let class = 1; //! est un mot-clé
}

method autre() {
    if (x = 5) {} //! une comparaison s'écrit « == »
    if x { } //! « ( » attendu après « if »
    println("${}"); //! interpolation vide
    f(1, 2; //! « ) » attendu
    try { } //! « try » est réservé
    let ok = 1;
}

method imbriquee() {
    if (true) {
method apres() { } //! il manque sans doute « } »
