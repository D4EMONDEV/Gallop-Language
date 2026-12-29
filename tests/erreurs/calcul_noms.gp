// Un type ou une constante du programme cache la fonction de calcul du même nom.
struct floor { x: int; }
struct PI { x: int; }
let ceil = 5;
method main() {
    println(floor(2.5)); //! « floor » n'a pas de constructeur. Solution : écris « floor { champ: valeur } ».
    println(ceil(2.5)); //! « ceil » est une constante, pas une méthode.
    println(floor); //! « floor » est un type, pas une valeur.
    println(PI); //! « PI » est un type, pas une valeur.
    println(ceil + round(2.5));
}
