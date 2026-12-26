// Une bibliothèque déjà compilée ne dit pas la taille de ses nombres.
extern "libz.so.1" {
    class Flux;
    struct Bon { a: int32; b: uint8[32]; c: double; d: string?; e: Flux?; f: Autre; }
    struct Autre { a: int64; b: bool; c: float; }
    struct Fautes { a: int; b: int[3]; c: char; d: uint64; e: Bon?; } //! dites la taille de ce nombre, que la bibliothèque n'indique pas : int32 | dites la taille de ce nombre | une bibliothèque range un caractère dans un nombre : dites sa taille, comme uint8 ou uint32 | un nombre de Gallop a 64 bits, signe compris : écrivez « int64 » | écrivez une class à la place de cette struct
    struct Tableau { a: int[TAILLE]; } //! dites la taille de ce nombre
    method(int) crc32(debut: int, texte: string, n: int); //! dites la taille de ce nombre
    method(char) adler32(c: char, t: char[]); //! une bibliothèque range un caractère dans un nombre | une bibliothèque range un caractère dans un nombre
    method(int32) deflate(t: int[], u: int64[], f: (int32) => int, g: (int) => int32); //! dites la taille de ce nombre | dites la taille de ce nombre
    method inflate(d: Date, g: (int) => void, m: int[string]); //! seul le compilateur C sait comment elle est rangée, d'après « time.h » ; décrivez-la aussi dans ce bloc | dites la taille de ce nombre | ce type n'existe que dans Gallop
    method(Bon) inflateEnd(b: Bon, c: Bon?, d: Bon[]);
}
extern "time.h" { struct Date { annee: int; } }
let TAILLE = 3;
method main() { }
