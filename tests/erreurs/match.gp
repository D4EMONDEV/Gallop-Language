enum Dir { Nord, Sud, Est }
enum Forme { Point, Cercle(rayon: double), Rect(l: double, h: double) }
class K { var x: int; constructor(d: Dir) { match (d) { Nord => x = 1; else => {} } } } //! x

method(int) sansRetour(d: Dir) { match (d) { Nord => return 1; Sud => return 2; Est => {} } } //! peut se terminer sans renvoyer de valeur

method main() {
    let d = Dir.Nord;
    let f = Forme.Cercle(1.0);
    match (d) { Nord => {} } //! ce « match » ne traite pas : Sud, Est
    match (d) {} //! ne traite pas : Nord, Sud, Est
    match (true) { true => {} } //! ne traite pas : false
    match (3) { 3 => {} } //! un « match » sur « int » doit se terminer par « else »
    match ("a") { "a" => {} } //! doit se terminer par « else »
}

method suite(q: Dir?, s: string?, f: Forme, d: Dir, x: double) {
    match (q) { Nord, Sud, Est => {} } //! ne traite pas : null
    match (s) { null => {} } //! doit se terminer par « else »
    match (x) { else => {} } //! examine un enum, une interface, une classe, int, char, string ou bool, pas « double »
    match (d) { Nord => {} Nord => {} else => {} } //! ce cas est déjà traité plus haut
    match (d) { Nord => {} else => {} Sud => {} } //! « else » doit être le dernier cas
    match (1) { 1 => {} 2, 1 => {} else => {} } //! ce cas est déjà traité plus haut
    match ("a") { "a", "b", "a" => {} else => {} } //! ce cas est déjà traité plus haut
    match (1) { 'a' => {} else => {} } //! ce motif est de type « char », mais la valeur examinée est de type « int »
    match (1) { x => {} else => {} } //! un motif sur « int » est une valeur ou une constante ; « x » n'en est pas une
    match (d) { null => {} else => {} } //! n'est jamais null
    match (d) { "a" => {} else => {} } //! ce motif est de type « string »
    match (d) { Haut => {} else => {} } //! n'a pas de cas « Haut »
}
