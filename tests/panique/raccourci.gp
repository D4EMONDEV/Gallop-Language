//! raccourci.gp:7 : indice 2 hors limites (longueur 0)
method(string) vider(t: string[]) {
    while (t.length > 0) { t.pop(); }
    return "x" + "y";
}
method main() { let t = ["a" + "b", "c", "d"];
    t[2] = vider(t);
}
