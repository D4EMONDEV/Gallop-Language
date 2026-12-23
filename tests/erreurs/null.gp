class N { var v: int = 0; var s: N?; weak var w: N?; }

method prend(n: N) {}

method f(n: N?) {
    n.v = 1; //! peut être null
    prend(n); //! peut être null
    if (n != null) {
        n.v = 1;
        prend(n);
        prend(n.s); //! peut être null
        if (n.s != null) {
            n.s.v = 1; //! copiez-la dans une variable « let »
        }
    }
    prend(n); //! peut être null
    if (n != null || n.v == 1) {} //! peut être null
    if (n == null) { n.v = 2; } //! peut être null
}

method boucle(debut: N) {
    var n: N? = debut;
    n.v = 1;
    while (true) {
        n.v = 2; //! peut être null
        n = n!.s;
        n.v = 3; //! peut être null
    }
}

method imbriquees(debut: N?) {
    var n = debut;
    if (n == null) { return; }
    while (n.v < 5) { //! peut être null
        n.v = 1; //! peut être null
        for (;;) {
            if (true) { { n = null; } } else { n = debut; }
            break;
        }
    }
    n.v = 1; //! peut être null
    n = N {};
    for (let i in [1, 2]) {
        n.v = i; //! peut être null
        n = n!.s;
    }
}

method main() {
    let a: N = null; //! ne peut pas être null ; déclarez le type « N? »
    let b = N {};
    if (b == null) {} //! n'est jamais null
    if (1 == null) {} //! cette valeur de type « int » n'est jamais null
    println("${b!.v}"); //! « ! » est inutile
    weak var c = b;
    if (c != null) { c.v = 1; } //! copiez-la dans une variable « let »
    weak let d = b; //! doit être « var »
    weak var e: int = 1; //! doit avoir un type de classe « T? »
}
