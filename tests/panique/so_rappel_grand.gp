//! so_rappel_grand.gp:6:40 Pour la fonction donnée au C, 5000000000 n'entre pas dans un « int32 ».
extern "libc.so.6" or "msvcrt.dll" {
    struct Nombre { n: int32; }
    method qsort(t: int32[], n: int, taille: int, f: (Nombre?, Nombre?) => int32);
}
method main() { qsort([1, 2, 3], 3, 4, (a, b) => 5_000_000_000); }
