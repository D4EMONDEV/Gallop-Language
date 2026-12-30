class Compteur { var n: int = 9223372036854775805; }
method main() {
    let c = Compteur { };
    while (true) {
        c.n++; //! trop_grand_champ.gp:5:9 9223372036854775807 + 1 est trop grand pour un « int ».
        println(c.n);
    }
}
