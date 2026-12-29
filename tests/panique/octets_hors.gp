method main() {
    let o = [72, 105, 300];
    println(writeBytes("/dev/null", [255, 0]));
    println(writeBytes("/dev/null", o)); //! octets_hors.gp:4:13 300 n'est pas un octet, à la place 2 : il faut un nombre de 0 à 255.
}
