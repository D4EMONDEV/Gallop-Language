//! tri_modifie.gp:3 : le critère de tri a modifié le tableau
method(int) f(t: string[]) { t.push("z"); return 1; }
method main() { let t = ["a" + "b", "c"]; t.sortBy(x => f(t)); }
