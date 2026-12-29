// Personne n'appelle un destructeur, pas même l'objet.
class M {
    constructor() { destructor(); } //! Un destructeur ne s'appelle pas : il se lance tout seul, quand l'objet disparaît.
    method f() { this.destructor(); let g = this.destructor; } //! Un destructeur ne s'appelle pas : il se lance tout seul, quand l'objet disparaît. | Un destructeur ne s'appelle pas : il se lance tout seul, quand l'objet disparaît.
    method g() { let u = destructor(1); let v = destructor; } //! Un destructeur ne s'appelle pas : il se lance tout seul, quand l'objet disparaît. | Un destructeur ne s'appelle pas : il se lance tout seul, quand l'objet disparaît.
    method h() { if (true) {
    destructor() { } //! « destructor » n'a rien à faire dans une méthode. Solution : il manque sans doute « } » un peu plus haut.
}
method main() { }
