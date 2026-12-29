method main() {
    let o: int[] = [];
    o.pushInt(65535, 2);
    o.pushInt(-32768, 2);
    println(o);
    o.pushInt(65536, 2); //! octets_trop.gp:6:5 65536 ne tient pas sur 2 octets.
}
