// Une méthode qui s'appelle elle-même 331 millions de fois.
method(int) fib(n: int) {
    return if (n < 2) n else fib(n - 1) + fib(n - 2);
}

method main() {
    println(fib(40));
}
