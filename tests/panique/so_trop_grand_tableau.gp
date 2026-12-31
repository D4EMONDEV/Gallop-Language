//! so_trop_grand_tableau.gp:2:52 Pour « strnlen », 256 n'entre pas dans un « uint8 ».
extern "libc.so.6" or "msvcrt.dll" { method(int64) strnlen(t: uint8[], n: int); }
method main() { println("${strnlen([65, 255, 0], 3)}"); println(strnlen([65, 256, 0], 3)); }
