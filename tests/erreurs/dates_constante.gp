// Une constante du programme cache la fonction « date ».
let date = 3;
method main() {
    println(date(2026, 1, 1)); //! « date » est une constante, pas une méthode.
    println(date + now().day);
}
