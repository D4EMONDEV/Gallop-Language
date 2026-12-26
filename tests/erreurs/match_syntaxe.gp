enum Dir { Nord, Sud }
enum Dir2 { E() } //! un cas sans données s'écrit sans parenthèses

method main(d: Dir) {
    match (1) { 1 + 1 => {} else => {} } //! après le motif
    let c = match (d) { Nord => { 1 } else => 2; }; //! pour donner cette valeur au cas, écrivez « give valeur; »
    println(match (d) { Nord => 1 else => 2; }); //! « ; » attendu
    match (d) { Nord -> 1; else => 2; } //! « => » attendu après le motif
    match (d) { Nord => println(1) else => println(2); } //! « ; » attendu
    let a = 1; let b = ; //! expression attendue
    match (d) { case Nord => 1; } //! « => » attendu
    match d { Nord => {} } //! « ( » attendu
    let x = 5 //! « ; » attendu
}
enum { A } //! nom d'enum attendu
enum Manque { A B } //! « } » attendu
method apres() { let z = ; } //! expression attendue
