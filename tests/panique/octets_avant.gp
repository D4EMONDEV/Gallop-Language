method main() {
    let o = [1, 2, 3];
    var place = 0;
    place--;
    println(o.littleIntAt(place, 1)); //! octets_avant.gp:5:13 Un nombre de 1 octet ne tient pas à la place -1 : le tableau a 3 octets.
}
