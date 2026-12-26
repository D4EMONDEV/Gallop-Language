let TAILLE = 3;
let JOURS: string[3] = ["lundi", "mardi", "mercredi"];
let QUITTER = 'q';
let ETE = Saison.Ete;
let VRAI = true;
let ZERO = 0;
enum Saison { Hiver, Ete }

method motifs(n: int, c: char, s: Saison, b: bool, t: string) {
    match (n) { TAILLE => {} 3 => {} else => {} } //! ce cas est déjà traité plus haut
    match (n) { 0, ZERO => {} else => {} } //! ce cas est déjà traité plus haut
    match (n) { QUITTER => {} else => {} } //! ce motif est de type « char », mais la valeur examinée est de type « int »
    match (c) { QUITTER(x) => {} else => {} } //! un motif sur « char » est une valeur ou une constante ; « QUITTER » n'en est pas une
    match (s) { ETE => {} Ete => {} Hiver => {} } //! ce cas est déjà traité plus haut
    match (s) { ETE => {} } //! ce « match » ne traite pas : Hiver
    match (s) { ABSENT => {} else => {} } //! l'enum « Saison » n'a pas de cas « ABSENT »
    match (b) { VRAI => {} true => {} false => {} } //! ce cas est déjà traité plus haut
    match (t) { JOURS => {} else => {} } //! ce motif est de type « string[3] », mais la valeur examinée est de type « string »
}
method nuls(n: int?) {
    match (n) { null => {} null => {} else => {} } //! ce cas est déjà traité plus haut
    match (absent) { null => {} null => {} else => {} } //! nom inconnu « absent »
}
method cache(n: int, TAILLE: int) {
    match (n) { TAILLE => {} else => {} } //! un motif sur « int » est une valeur ou une constante ; « TAILLE » n'en est pas une
}
method main() {}
