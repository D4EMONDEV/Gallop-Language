method main() {
    let o = [1, 2, 3, 256];
    println(o.intAt(0, 3));
    println(o.littleIntAt(1, 3)); //! octets_nombre.gp:4:13 256 n'est pas un octet, à la place 3 : il faut un nombre de 0 à 255.
}
