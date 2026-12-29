//! division.gp:5:16 On ne peut pas diviser par zéro.
method(int) zero() { return 0; }
method main() {
    printf("avant");
    println("${10 / zero()}");
}
