method main() {
    let o = [72, 105, 300];
    println(writeBytes("/dev/null", [255, 0]));
    println(writeBytes("/dev/null", o)); //! 300 n'est pas un octet (place 2) : il faut un nombre de 0 à 255
}
