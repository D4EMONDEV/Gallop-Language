// La bibliothèque est là : ses noms sont vérifiés.
extern "libz.so.1" {
    method(uint32) crc32(debut: int, texte: string, n: int);
    method(uint32) crc23(debut: int, texte: string, n: int); //! « crc23 » n'existe pas dans « libz.so.1 ».
    let Z_BEST_SPEED: int32; //! « Z_BEST_SPEED » n'existe pas dans « libz.so.1 ». Pourquoi : une bibliothèque ne contient pas les constantes de son fichier .h. Solution : écris « let Z_BEST_SPEED = 1; », avec sa valeur, en dehors de ce bloc.
}
extern "libz.so.1" { method(int64) malloc(n: int); } //! « malloc » n'existe pas dans « libz.so.1 ».
extern "zlib1.dll" or "libz.so.1" { method(int64) calloc(n: int); } //! « calloc » n'existe pas dans « libz.so.1 ».
extern "libc.so.6" {
    method(int32) optind(); //! « optind » est une variable de « libc.so.6 », pas une fonction. Solution : écris « let optind: type; ».
    let strlen: int32; //! « strlen » est une fonction de « libc.so.6 », pas une variable. Solution : écris « method strlen(); ».
}
extern "libgallop_absente.so.3" { method(int32) truc(n: int); } //! « libgallop_absente.so.3 » n'est pas installée sur cet ordinateur : je ne peux pas vérifier ses noms.
method main() { println(crc32(0, "abc", 3)); }
