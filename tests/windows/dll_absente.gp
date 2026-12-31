// La bibliothèque manque : le programme le dit avant de commencer.
//! dll_absente.gp:3:0 Je ne trouve pas « gallop_absente.dll ». Solution : mets ce fichier dans le même dossier que le programme.
extern "gallop_absente.dll" { method(int32) truc(n: int); }
method main() { println("jamais"); println(truc(1)); }
