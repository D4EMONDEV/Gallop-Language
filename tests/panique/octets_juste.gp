method main() {
    println(writeBytes("/dev/null", [0, 255]));
    println(writeBytes("/dev/null", [0, 256])); //! octets_juste.gp:3:13 256 n'est pas un octet, à la place 1 : il faut un nombre de 0 à 255.
}
