method main() {
    let n = 2305843009213693952; // 8 octets par int : le total déborde et vaudrait 0
    println([0; n].length); //! Il n'y a plus assez de mémoire.
}
