// Un nombre qui ne tient pas dans la taille annoncée n'est jamais coupé en silence.
//! so_trop_grand.gp:3:52 Pour « toupper », 5000000000 n'entre pas dans un « int32 ».
extern "libc.so.6" or "msvcrt.dll" { method(int32) toupper(c: int32); }
method main() { println(toupper(5_000_000_000)); }
