//! division.gp:5 : division par zéro
method(int) zero() { return 0; }
method main() {
    printf("avant");
    println("${10 / zero()}");
}
