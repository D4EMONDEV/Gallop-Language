// Une bibliothèque qui n'est pas installée arrête le programme dès le départ.
//! so_absente.gp:3:8 La bibliothèque « libgallop_absente.so.3 » n'est pas installée sur cet ordinateur.
extern "libgallop_absente.so.3" { method(int32) truc(n: int); }

method main() {
    println("jamais affiché");
    if (truc(0) == 0) { println("jamais non plus"); }
}
