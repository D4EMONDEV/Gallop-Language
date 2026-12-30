// Une fonction qui s'appelle elle-même, et dont le nombre grandit vite.
method(int) monte(n: int, tours: int) { return if (tours == 0) n else monte(n * 10 + tours % 10, tours - 1); } //! limites_recursion.gp:2:77 1987654321098765432 * 10 est trop grand pour un « int ».
method main() {
    println(monte(1, 17));
    println(monte(1, 19));
}
