let SANS_VALEUR; //! Une constante a toujours une valeur. Solution : écris « let SANS_VALEUR = ...; ».
let SANS_VALEUR_NON_PLUS: int; //! Une constante a toujours une valeur. Solution : écris « let SANS_VALEUR_NON_PLUS = ...; ».
let = 3; //! Il manque le nom de la constante.
let class = 3; //! « class » est un mot de Gallop : il ne peut pas servir de nom. Solution : choisis un autre nom.
let OUBLI = 3 //! Il manque « ; » après la valeur de la constante.
let SUITE = 4;
let A B = 4; //! Il manque « = » après le nom de la constante.
var COMPTEUR = 0; //! Une « var » se déclare dans une méthode. Solution : en dehors, « let » déclare une constante.
private var AUTRE = 0; //! Une « var » se déclare dans une méthode. Solution : en dehors, « let » déclare une constante.
var DEUX_FAUTES = (; //! Une « var » se déclare dans une méthode. Solution : en dehors, « let » déclare une constante. | Il manque une valeur ici.
let C = (1 + ; //! Il manque une valeur ici.
let D = [1, 2; //! Il manque « ] » ou « , » après un élément du tableau.
private let E = ; //! Il manque une valeur ici.
weak var LIEN: P? = null; //! Une « weak » se déclare dans une méthode. Solution : en dehors, « let » déclare une constante.
private weak let SUIVANTE = 1; //! Une « weak » se déclare dans une méthode. Solution : en dehors, « let » déclare une constante.
enum Avant { A }
3; //! Je ne comprends pas ce que tu déclares ici. Solution : commence par « let », « method », « class », « struct », « enum », « interface », « exception » ou « test ».
let CACHEE = (; // passée sous silence : après une instruction, un « let » vient sans doute d'une méthode refermée trop tôt
enum Ici { A }
private 3; //! Je ne comprends pas ce que tu déclares après « private ». Solution : continue par « let », « method », « class », « struct », « enum », « interface » ou « exception ».
enum Apres { A }
println("a"); //! Je ne comprends pas ce que tu déclares ici. Solution : commence par « let », « method », « class », « struct », « enum », « interface », « exception » ou « test ».
method main() {}
