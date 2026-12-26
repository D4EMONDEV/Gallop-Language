method main() {
    println(writeBytes("/dev/null", [0, 255]));
    println(writeBytes("/dev/null", [0, 256])); //! 256 n'est pas un octet (place 1) : il faut un nombre de 0 à 255
}
