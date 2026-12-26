// Une erreur ne peut pas traverser le C.
//! dans une fonction appelée par le C
extern "libc.so.6" {
    struct Nombre { n: int32; }
    method qsort(t: int32[], n: int, taille: int, f: (Nombre?, Nombre?) => int32);
}

exception Oups { n: int; }
method(int) compare(a: int, b: int) { if (a == 3 || b == 3) { throw Oups { n: 3 }; } return a - b; }

method main() {
    try { qsort([1, 2, 3], 3, 4, (a, b) => compare(a!.n, b!.n)); } catch (e) { println("jamais"); }
}
