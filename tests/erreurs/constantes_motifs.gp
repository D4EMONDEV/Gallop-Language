let TAILLE = 3;
let JOURS: string[3] = ["lundi", "mardi", "mercredi"];
let QUITTER = 'q';
let ETE = Saison.Ete;
let VRAI = true;
let ZERO = 0;
enum Saison { Hiver, Ete }

method motifs(n: int, c: char, s: Saison, b: bool, t: string) {
    match (n) { TAILLE => {} 3 => {} else => {} } //! Ce cas est déjà traité plus haut.
    match (n) { 0, ZERO => {} else => {} } //! Ce cas est déjà traité plus haut.
    match (n) { QUITTER => {} else => {} } //! Ce cas est de type « char », mais la valeur examinée est de type « int ».
    match (c) { QUITTER(x) => {} else => {} } //! Ici, un cas est une valeur de type « char » ou une constante, et « QUITTER » n'en est pas une. Pourquoi : ce nom vient de constantes_motifs.gp. Solution : ajoute « import constantes_motifs; ».
    match (s) { ETE => {} Ete => {} Hiver => {} } //! Ce cas est déjà traité plus haut.
    match (s) { ETE => {} } //! Ce « match » oublie : Hiver. Solution : ajoute ces cas, ou « else ».
    match (s) { ABSENT => {} else => {} } //! L'enum « Saison » n'a pas de cas « ABSENT ».
    match (b) { VRAI => {} true => {} false => {} } //! Ce cas est déjà traité plus haut.
    match (t) { JOURS => {} else => {} } //! Ce cas est de type « string[3] », mais la valeur examinée est de type « string ».
}
method nuls(n: int?) {
    match (n) { null => {} null => {} else => {} } //! Ce cas est déjà traité plus haut.
    match (absent) { null => {} null => {} else => {} } //! Je ne connais pas le nom « absent ».
}
method cache(n: int, TAILLE: int) {
    match (n) { TAILLE => {} else => {} } //! Ici, un cas est une valeur de type « int » ou une constante, et « TAILLE » n'en est pas une.
}
method main() {}
