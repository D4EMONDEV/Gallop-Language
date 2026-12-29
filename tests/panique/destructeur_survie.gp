// Un objet que son destructeur a rangé quelque part serait encore utilisé une fois mort.
class Balle {
    let sac: Balle[];
    destructor() { sac.push(this); } //! destructeur_survie.gp:4:5 Un objet « Balle » sert encore après son destructeur.
}
method main() {
    let sac: Balle[] = [];
    { let b = Balle { sac: sac }; }
    println(sac.length);
}
