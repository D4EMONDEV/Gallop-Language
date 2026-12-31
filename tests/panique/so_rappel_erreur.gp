// Une erreur ne peut pas traverser le C.
//! so_rappel_erreur.gp:9:63 Personne n'attrape cette erreur, lancée dans une fonction appelée par le C : Oups { n: 3 }
extern "libc.so.6" or "msvcrt.dll" {
    struct Nombre { n: int32; }
    method qsort(t: int32[], n: int, taille: int, f: (Nombre?, Nombre?) => int32);
}

exception Oups { n: int; }
method(int) compare(a: int, b: int) { if (a == 3 || b == 3) { throw Oups { n: 3 }; } return a - b; }

method main() {
    try { qsort([1, 2, 3], 3, 4, (a, b) => compare(a!.n, b!.n)); } catch (e) { println("jamais"); }
}
