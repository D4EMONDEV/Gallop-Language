//! raccourci.gp:7:5 La place 2 n'existe pas : le tableau est vide.
method(string) vider(t: string[]) {
    while (t.length > 0) { t.pop(); }
    return "x" + "y";
}
method main() { let t = ["a" + "b", "c", "d"];
    t[2] = vider(t);
}
