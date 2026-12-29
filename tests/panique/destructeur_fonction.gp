// La fonction garde l'objet, même si personne ne l'a nommé.
class Minuteur {
    let restes: (() => int)[];
    let n: int;
    destructor() { restes.push(() => n); } //! destructeur_fonction.gp:5:5 Un objet « Minuteur » sert encore après son destructeur.
}
method main() {
    let restes: (() => int)[] = [];
    { let m = Minuteur { restes: restes, n: 3 }; }
    println(restes[0]());
}
