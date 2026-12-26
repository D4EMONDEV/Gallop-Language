// Un objet que son destructeur a rangé quelque part serait encore utilisé une fois mort.
class Balle {
    let sac: Balle[];
    destructor() { sac.push(this); } //! destructeur_survie.gp:4 : un objet « Balle » est encore utilisé après son destructeur
}
method main() {
    let sac: Balle[] = [];
    { let b = Balle { sac: sac }; }
    println(sac.length);
}
