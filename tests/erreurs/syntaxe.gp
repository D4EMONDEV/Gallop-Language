abstract Panne { } //! « class » attendu après « abstract »
method(int) f(int a) { return 1; } //! un paramètre s'écrit « a: int »

struct S {
    var x: int; //! un champ de struct s'écrit « nom: type; », sans « var »
    y: int;
}

class C {
    x: int; //! « let », « var », « method », « constructor » ou « destructor » attendu dans une classe
    let private y: int; //! « private » est un mot-clé et ne peut pas servir de nom
    let z: int;
}

method main() {
    let x = 5 //! « ; » attendu à la fin de l'instruction
    let y = ; //! expression attendue
    let class = 1; //! « class » est un mot-clé et ne peut pas servir de nom
}

method autre() {
    if (x = 5) {} //! une comparaison s'écrit « == »
    if x { } //! « ( » attendu après « if »
    println("${}"); //! interpolation vide
    f(1, 2; //! « ) » attendu après les arguments
    extends Panne; //! expression attendue
    let ok = 1;
}

method imbriquee() {
    if (true) {
method apres() { } //! « method » dans le corps d'une méthode ; il manque sans doute « } » avant
