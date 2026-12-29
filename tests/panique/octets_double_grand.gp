method main() {
    let o: int[] = [];
    o.pushDouble(3.4e38, 4);
    o.pushDouble(-1.0e39, 8);
    o.pushLittleDouble(-1.0e39, 4); //! octets_double_grand.gp:5:5 -1e+39 ne tient pas sur 4 octets.
}
