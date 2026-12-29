//! null_remplir_indice.gp:4:5 La place 2 n'existe pas : le tableau a 2 éléments, de 0 à 1.
method main() { let t: int?[] = [1, 2, 3];
    t.pop();
    t[2] ??= 4; }
