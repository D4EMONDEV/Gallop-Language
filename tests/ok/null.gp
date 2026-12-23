// Après un test, une variable T? est utilisable comme un T.
class N {
    let v: int;
    var suivant: N?;
}

method(int) somme(tete: N?) {
    var total = 0;
    var n = tete;
    while (n != null) {
        total += n.v;
        n = n.suivant;
    }
    return total;
}

method(int) sommeFor(tete: N?) {
    var total = 0;
    for (var n = tete; n != null; n = n.suivant) {
        if (n.v == 2) {
            continue;
        }
        total += n.v;
    }
    return total;
}

method(int) valeur(n: N?) {
    if (n == null) {
        return -1;
    }
    return n.v;
}

method(string) paire(a: N?, b: N?) {
    if (a != null && b != null && a.v < b.v) {
        return "croissante";
    } else if (a == null || b == null) {
        return "incomplete";
    }
    return "decroissante ${a.v} ${b.v}";
}

method(N) ouDefaut(n: N?) {
    var r = n;
    if (r == null) {
        r = N { v: 42 };
    }
    return r;
}

method(N) attendre() {
    var essai = 0;
    var n: N? = null;
    while (n == null) {
        essai++;
        if (essai == 3) {
            n = N { v: essai };
        }
    }
    return n;
}

method(bool) loin(n: N?) {
    return !(n == null) && n.v > 10 || n == null;
}

// Une boucle n'oublie que les variables qu'elle modifie.
method(int) imbriquees(debut: N?) {
    var total = 0;
    var n = debut;
    while (n != null) {
        for (var i = 0; i < 2; i++) { total += n.v; }
        while (total % 7 != 0) { total++; }
        total += n.v;
        for (var m = n.suivant; m != null; m = m.suivant) { total += m.v * n.v; }
        n = n.suivant;
    }
    return total;
}

method main() {
    let l = N { v: 1, suivant: N { v: 2, suivant: N { v: 3 } } };
    println("${somme(l)} ${somme(null)} ${sommeFor(l)}");
    println("${valeur(l)} ${valeur(null)}");
    println("${paire(l, l.suivant)}, ${paire(l, null)}, ${paire(l.suivant, l)}");
    println("${ouDefaut(l).v} ${ouDefaut(null).v} ${attendre().v}");
    println("${l.suivant!.suivant!.v} ${l.suivant!.suivant!.suivant == null}");
    println("${loin(null)} ${loin(l)} ${loin(N { v: 11 })}");
    println("${imbriquees(l)}");
    let m: N? = l;
    println("${m == l} ${m != l.suivant} ${l == l}");
}
