//! null_remplir.gp:5 : indice 2 hors limites (longueur 1)
method(int) vide(t: int?[]) { t.pop(); t.pop(); return 3; }
method main() {
    let t: int?[] = [1, null, null];
    t[2] ??= vide(t);
}
