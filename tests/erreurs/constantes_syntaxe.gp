let SANS_VALEUR; //! une constante a toujours une valeur : let SANS_VALEUR = ...;
let SANS_VALEUR_NON_PLUS: int; //! une constante a toujours une valeur : let SANS_VALEUR_NON_PLUS = ...;
let = 3; //! nom de constante attendu
let class = 3; //! « class » est un mot-clé et ne peut pas servir de nom
let OUBLI = 3 //! « ; » attendu après la valeur de la constante
let SUITE = 4;
let A B = 4; //! « = » attendu après le nom de la constante
var COMPTEUR = 0; //! une « var » se déclare dans une méthode ; ici, « let » déclare une constante
private var AUTRE = 0; //! une « var » se déclare dans une méthode
var DEUX_FAUTES = (; //! une « var » se déclare dans une méthode | expression attendue
let C = (1 + ; //! expression attendue
let D = [1, 2; //! « ] » attendu
private let E = ; //! expression attendue
weak var LIEN: P? = null; //! une « weak » se déclare dans une méthode ; ici, « let » déclare une constante
private weak let SUIVANTE = 1; //! une « weak » se déclare dans une méthode
enum Avant { A }
3; //! « let », « method », « class », « struct », « enum », « interface », « exception » ou « test » attendu ici
let CACHEE = (; // passée sous silence : après une instruction, un « let » vient sans doute d'une méthode refermée trop tôt
enum Ici { A }
private 3; //! « let », « method », « class », « struct », « enum », « interface » ou « exception » attendu après « private »
enum Apres { A }
println("a"); //! « let », « method », « class », « struct », « enum », « interface », « exception » ou « test » attendu ici
method main() {}
