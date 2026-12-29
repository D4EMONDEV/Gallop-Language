// Les fautes dans l'écriture d'un test. Après chacune, la suite est lue normalement.
let X = 3;
test "a ${X}" { rien(3) } //! Le nom d'un test est un simple texte. Solution : retire « ${...} ». | Il manque « ; » à la fin de l'instruction.
test "" { } //! Ce test n'a pas de nom. Solution : dis ce qu'il vérifie, « test "ce qu'il vérifie" { check(...); } ».
test "  " { } //! Ce test n'a pas de nom. Solution : dis ce qu'il vérifie, « test "ce qu'il vérifie" { check(...); } ».
test "deux\nlignes" { } //! Le nom d'un test tient sur une seule ligne.
private test "privé" { rien(3) } //! « private » est de trop devant un test : rien ne peut l'appeler. | Il manque « ; » à la fin de l'instruction.
private test sans { } //! Je ne comprends pas ce test. Solution : écris « test "ce qu'il vérifie" { check(...); } ».
method rien(n: int) { }
test() { } //! Je ne comprends pas ce test. Solution : écris « test "ce qu'il vérifie" { check(...); } ».
test "sans accolade"; //! Il manque « { » pour ouvrir le bloc.

class Boite {
    let test: int = 3;
    test "dans une classe" { rien(3) } //! Un test s'écrit en dehors des types. Solution : il manque peut-être « } » un peu plus haut. | Il manque « ; » à la fin de l'instruction.
    method test() { let test = 3; println(test) } //! Il manque « ; » à la fin de l'instruction.
}

enum Sens { Nord method rien() { } test "dans un enum" { } } //! Un test s'écrit en dehors des types. Solution : il manque peut-être « } » un peu plus haut.

test "un test jamais fermé" {
    if (X == 3) {
test "le suivant" { println(3) } //! « test » n'a rien à faire dans un test. Solution : il manque sans doute « } » un peu plus haut. | Il manque « ; » à la fin de l'instruction.

method f() {
    test "dans une méthode" { } //! « test » n'a rien à faire dans une méthode. Solution : il manque sans doute « } » un peu plus haut.
} //! Je ne comprends pas ce que tu déclares ici. Solution : commence par « let », « method », « class », « struct », « enum », « interface », « exception » ou « test ».

test "le dernier" { } fin //! Je ne comprends pas ce que tu déclares ici. Solution : commence par « let », « method », « class », « struct », « enum », « interface », « exception » ou « test ».
