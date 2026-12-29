enum Dir { Nord, Sud }
enum Dir2 { E() } //! Un cas sans données s'écrit sans parenthèses. Solution : écris « E ».

method main(d: Dir) {
    match (1) { 1 + 1 => {} else => {} } //! Il manque « => » après le motif. Solution : écris « motif => ... ».
    let c = match (d) { Nord => { 1 } else => 2; }; //! Cette valeur ne sert à rien toute seule. Solution : pour que le cas la donne, écris « give valeur; ».
    println(match (d) { Nord => 1 else => 2; }); //! Il manque « ; » après la valeur du cas.
    match (d) { Nord -> 1; else => 2; } //! Il manque « => » après le motif. Solution : écris « motif => ... ».
    match (d) { Nord => println(1) else => println(2); } //! Il manque « ; » à la fin de l'instruction.
    let a = 1; let b = ; //! Il manque une valeur ici.
    match (d) { case Nord => 1; } //! « case » est de trop : un cas commence par sa valeur. Solution : écris « 1 => ...; ».
    match d { Nord => {} } //! Il manque « ( » après « match ». Solution : écris « match (valeur) { ... } ».
    let x = 5 //! Il manque « ; » à la fin de l'instruction.
}
enum { A } //! Il manque le nom de l'enum.
enum Manque { A B } //! Il manque « } » ou « , » après un cas d'enum.
method apres() { let z = ; } //! Il manque une valeur ici.
