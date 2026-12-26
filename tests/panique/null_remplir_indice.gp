//! null_remplir_indice.gp:4 : indice 2 hors limites (longueur 2)
method main() { let t: int?[] = [1, 2, 3];
    t.pop();
    t[2] ??= 4; }
