// La bibliothèque est là, mais pas cette fonction.
//! dll_sans_nom.gp:3:0 La bibliothèque « kernel32.dll » de cet ordinateur ne contient pas « TrucAbsent ».
extern "kernel32.dll" { method(int32) TrucAbsent(n: int); }
method main() { println("jamais"); println(TrucAbsent(1)); }
