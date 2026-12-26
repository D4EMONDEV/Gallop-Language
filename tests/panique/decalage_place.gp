class C { var bits: int = 1; }
method main() {
    let c = C { };
    var n = 3;
    while (true) {
        c.bits >>>= n; //! décalage d'un nombre négatif de bits (-2)
        n -= 5;
    }
}
