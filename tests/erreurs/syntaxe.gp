abstract Panne { } //! Il manque « class » après « abstract ».
method(int) f(int a) { return 1; } //! Le nom d'un paramètre vient avant son type. Solution : écris « a: int ».

struct S {
    var x: int; //! Un champ de struct s'écrit sans « var ». Solution : écris « nom: type; ».
    y: int;
}

class C {
    x: int; //! Je ne comprends pas ce que tu déclares dans cette classe. Solution : commence par « let », « var », « method », « constructor » ou « destructor ».
    let private y: int; //! « private » est un mot de Gallop : il ne peut pas servir de nom. Solution : choisis un autre nom.
    let z: int;
}

method main() {
    let x = 5 //! Il manque « ; » à la fin de l'instruction.
    let y = ; //! Il manque une valeur ici.
    let class = 1; //! « class » est un mot de Gallop : il ne peut pas servir de nom. Solution : choisis un autre nom.
}

method autre() {
    if (x = 5) {} //! « = » donne une valeur, il ne compare pas. Solution : pour comparer, écris « == ».
    if x { } //! Il manque « ( » après « if ». Solution : écris « if (condition) { ... } ».
    println("${}"); //! Il n'y a rien entre « ${ » et « } ». Solution : mets-y une valeur, ou retire-les.
    f(1, 2; //! Il manque « ) » après les arguments.
    extends Panne; //! Il manque une valeur ici.
    let ok = 1;
}

method imbriquee() {
    if (true) {
method apres() { } //! « method » n'a rien à faire dans une méthode. Solution : il manque sans doute « } » un peu plus haut.
