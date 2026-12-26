// La bibliothèque est là : ses noms sont vérifiés.
extern "libz.so.1" {
    method(uint32) crc32(debut: int, texte: string, n: int);
    method(uint32) crc23(debut: int, texte: string, n: int); //! « crc23 » n'existe pas dans « libz.so.1 »
    let Z_BEST_SPEED: int32; //! « Z_BEST_SPEED » n'existe pas dans « libz.so.1 » ; une bibliothèque ne contient pas les constantes de son fichier .h
}
extern "libz.so.1" { method(int64) malloc(n: int); } //! « malloc » n'existe pas dans « libz.so.1 »
extern "libc.so.6" {
    method(int32) optind(); //! « optind » est une variable de « libc.so.6 », pas une fonction : let optind: type;
    let strlen: int32; //! « strlen » est une fonction de « libc.so.6 », pas une variable : method strlen();
}
extern "libgallop_absente.so.3" { method(int32) truc(n: int); } //! « libgallop_absente.so.3 » n'est pas installée sur cet ordinateur : ses noms ne sont pas vérifiés
method main() { println(crc32(0, "abc", 3)); }
