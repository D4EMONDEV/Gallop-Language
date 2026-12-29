method main() {
    println([65, -1, 300].toText() ?? "null"); //! octets_negatif.gp:2:13 -1 n'est pas un octet, à la place 1 : il faut un nombre de 0 à 255.
}
