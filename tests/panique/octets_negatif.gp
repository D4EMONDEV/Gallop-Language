method main() {
    println([65, -1, 300].toText() ?? "null"); //! -1 n'est pas un octet (place 1) : il faut un nombre de 0 à 255
}
