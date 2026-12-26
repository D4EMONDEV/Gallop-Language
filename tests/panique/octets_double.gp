method main() {
    let o = [0; 9];
    println(o.doubleAt(1, 8));
    println(o.doubleAt(2, 8)); //! pas de nombre de 8 octets à la place 2 : le tableau en a 9
}
