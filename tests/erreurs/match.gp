enum Dir { Nord, Sud, Est }
enum Forme { Point, Cercle(rayon: double), Rect(l: double, h: double) }
class K { var x: int; constructor(d: Dir) { match (d) { Nord => x = 1; else => {} } } } //! Ce constructeur peut se terminer sans donner de valeur à : x.

method(int) sansRetour(d: Dir) { match (d) { Nord => return 1; Sud => return 2; Est => {} } } //! « sansRetour » peut se terminer sans renvoyer de « int ». Solution : ajoute un « return » sur ce chemin.

method main() {
    let d = Dir.Nord;
    let f = Forme.Cercle(1.0);
    match (d) { Nord => {} } //! Ce « match » oublie : Sud, Est. Solution : ajoute ces cas, ou « else ».
    match (d) {} //! Ce « match » oublie : Nord, Sud, Est. Solution : ajoute ces cas, ou « else ».
    match (true) { true => {} } //! Ce « match » oublie : false. Solution : ajoute ces cas, ou « else ».
    match (3) { 3 => {} } //! Un « match » sur un « int » doit se terminer par « else ».
    match ("a") { "a" => {} } //! Un « match » sur un « string » doit se terminer par « else ».
}

method suite(q: Dir?, s: string?, f: Forme, d: Dir, x: double) {
    match (q) { Nord, Sud, Est => {} } //! Ce « match » oublie : null. Solution : ajoute ces cas, ou « else ».
    match (s) { null => {} } //! Un « match » sur un « string? » doit se terminer par « else ».
    match (x) { else => {} } //! « match » examine un enum, une interface, une classe, int, char, string ou bool, pas un « double ».
    match (d) { Nord => {} Nord => {} else => {} } //! Ce cas est déjà traité plus haut.
    match (d) { Nord => {} else => {} Sud => {} } //! « else » doit être le dernier cas du « match ».
    match (1) { 1 => {} 2, 1 => {} else => {} } //! Ce cas est déjà traité plus haut.
    match ("a") { "a", "b", "a" => {} else => {} } //! Ce cas est déjà traité plus haut.
    match (1) { 'a' => {} else => {} } //! Ce cas est de type « char », mais la valeur examinée est de type « int ».
    match (1) { x => {} else => {} } //! Ici, un cas est une valeur de type « int » ou une constante, et « x » n'en est pas une.
    match (d) { null => {} else => {} } //! Une valeur de type « Dir » n'est jamais null.
    match (d) { "a" => {} else => {} } //! Ce cas est de type « string », mais la valeur examinée est de type « Dir ».
    match (d) { Haut => {} else => {} } //! L'enum « Dir » n'a pas de cas « Haut ».
}
