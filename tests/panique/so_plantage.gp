// Une bibliothèque touche à une mémoire interdite : ce que le programme avait affiché reste, et le message dit quelle fonction, et où.
//! so_plantage.gp:14:13 « strlen » a touché à une mémoire interdite.
extern "libc.so.6" or "msvcrt.dll" {
    method(int64) strlen(at: int);
    method(int32) abs(n: int32);
    method qsort(t: int64[], n: int64, size: int64, by: (int64, int64) => int32);
}

method main() {
    println("affiché avant");
    let t = [3, 1, 2];
    // Pendant ce tri, une autre fonction de la bibliothèque est appelée : elle ne doit pas prendre la place de la première.
    qsort(t, 3, 8, (a, b) => abs(-1));
    println(strlen(8));
}
