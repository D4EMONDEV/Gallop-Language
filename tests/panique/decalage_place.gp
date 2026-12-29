class C { var bits: int = 1; }
method main() {
    let c = C { };
    var n = 3;
    while (true) {
        c.bits >>>= n; //! decalage_place.gp:6:9 Un décalage attend un nombre de bits positif, et tu donnes -2.
        n -= 5;
    }
}
