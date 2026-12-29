//! null_remplir.gp:5:5 La place 2 n'existe pas : le tableau n'a qu'un élément, à la place 0.
method(int) vide(t: int?[]) { t.pop(); t.pop(); return 3; }
method main() {
    let t: int?[] = [1, null, null];
    t[2] ??= vide(t);
}
