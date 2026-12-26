// Les fautes dans l'écriture d'un test. Après chacune, la suite est lue normalement.
let X = 3;
test "a ${X}" { rien(3) } //! le nom d'un test est un simple texte, sans ${...} | « ; » attendu
test "" { } //! le nom d'un test dit ce qu'il vérifie : test "ce qu'il vérifie" { check(...); }
test "  " { } //! le nom d'un test dit ce qu'il vérifie
test "deux\nlignes" { } //! le nom d'un test tient sur une ligne
private test "privé" { rien(3) } //! « private » est inutile devant un test : rien ne peut l'appeler | « ; » attendu
private test sans { } //! un test s'écrit test "ce qu'il vérifie" { check(...); }
method rien(n: int) { }
test() { } //! un test s'écrit test "ce qu'il vérifie" { check(...); }
test "sans accolade"; //! « { » attendu pour ouvrir le bloc

class Boite {
    let test: int = 3;
    test "dans une classe" { rien(3) } //! un test s'écrit en dehors des types ; il manque peut-être « } » avant | « ; » attendu
    method test() { let test = 3; println(test) } //! « ; » attendu
}

enum Sens { Nord method rien() { } test "dans un enum" { } } //! un test s'écrit en dehors des types

test "un test jamais fermé" {
    if (X == 3) {
test "le suivant" { println(3) } //! « test » dans le corps d'un test ; il manque sans doute « } » avant | « ; » attendu

method f() {
    test "dans une méthode" { } //! « test » dans le corps d'une méthode ; il manque sans doute « } » avant
} //! « let », « method », « class », « struct », « enum », « interface », « exception » ou « test » attendu ici

test "le dernier" { } fin //! « exception » ou « test » attendu ici
