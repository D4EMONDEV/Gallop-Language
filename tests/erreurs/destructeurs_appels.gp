// Personne n'appelle un destructeur, pas même l'objet.
class M {
    constructor() { destructor(); } //! un destructeur ne s'appelle pas : il se lance quand l'objet disparaît
    method f() { this.destructor(); let g = this.destructor; } //! ne s'appelle pas | ne s'appelle pas
    method g() { let u = destructor(1); let v = destructor; } //! ne s'appelle pas | ne s'appelle pas
    method h() { if (true) {
    destructor() { } //! « destructor » dans le corps d'une méthode ; il manque sans doute « } » avant
}
method main() { }
