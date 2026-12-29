method main() {
    let o = [0; 9];
    println(o.doubleAt(1, 8));
    println(o.doubleAt(2, 8)); //! octets_double.gp:4:13 Un nombre de 8 octets ne tient pas à la place 2 : le tableau a 9 octets.
}
