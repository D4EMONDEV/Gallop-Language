// La fonction garde l'objet, même si personne ne l'a nommé.
class Minuteur {
    let restes: (() => int)[];
    let n: int;
    destructor() { restes.push(() => n); } //! destructeur_fonction.gp:5 : un objet « Minuteur » est encore utilisé
}
method main() {
    let restes: (() => int)[] = [];
    { let m = Minuteur { restes: restes, n: 3 }; }
    println(restes[0]());
}
