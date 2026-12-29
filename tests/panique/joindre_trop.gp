method main() {
    let t = [1, 2];
    let fin = 9223372036854775807;
    t.pushAll(-9223372036854775807..fin); //! Il n'y a plus assez de mémoire.
}
