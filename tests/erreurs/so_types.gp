// Une bibliothèque déjà compilée ne dit pas la taille de ses nombres.
extern "libz.so.1" {
    class Flux;
    struct Bon { a: int32; b: uint8[32]; c: double; d: string?; e: Flux?; f: Autre; }
    struct Autre { a: int64; b: bool; c: float; }
    struct Fautes { a: int; b: int[3]; c: char; d: uint64; e: Bon?; } //! Je ne connais pas la taille de ce nombre : la bibliothèque ne la dit pas. Solution : écris « int32 », le plus courant, « uint32 » s'il n'est jamais négatif, ou « int64 ». | Je ne connais pas la taille de ce nombre : la bibliothèque ne la dit pas. Solution : écris « int32 », le plus courant, « uint32 » s'il n'est jamais négatif, ou « int64 ». | Une bibliothèque range un caractère dans un nombre. Solution : dis sa taille, comme « uint8 » ou « uint32 » ; « char(n) » en fait ensuite un caractère. | Un nombre de Gallop a 64 bits, signe compris. Solution : écris « int64 ». | « Bon? » ne passe pas en C : le champ contient une adresse. Solution : écris une classe à la place de cette struct.
    struct Tableau { a: int[TAILLE]; } //! Je ne connais pas la taille de ce nombre : la bibliothèque ne la dit pas. Solution : écris « int32 », le plus courant, « uint32 » s'il n'est jamais négatif, ou « int64 ».
    method(int) crc32(debut: int, texte: string, n: int); //! Je ne connais pas la taille de ce nombre : la bibliothèque ne la dit pas. Solution : écris « int32 », le plus courant, « uint32 » s'il n'est jamais négatif, ou « int64 ».
    method(char) adler32(c: char, t: char[]); //! Une bibliothèque range un caractère dans un nombre. Solution : dis sa taille, comme « uint8 » ou « uint32 » ; « char(n) » en fait ensuite un caractère. | Une bibliothèque range un caractère dans un nombre. Solution : dis sa taille, comme « uint8 » ou « uint32 » ; « char(n) » en fait ensuite un caractère.
    method(int32) deflate(t: int[], u: int64[], f: (int32) => int, g: (int) => int32); //! Je ne connais pas la taille de ce nombre : la bibliothèque ne la dit pas. Solution : écris « int32 », le plus courant, « uint32 » s'il n'est jamais négatif, ou « int64 ». | Je ne connais pas la taille de ce nombre : la bibliothèque ne la dit pas. Solution : écris « int32 », le plus courant, « uint32 » s'il n'est jamais négatif, ou « int64 ».
    method inflate(d: Date, g: (int) => void, m: int[string]); //! « Date » ne passe pas en C : seul le compilateur C sait comment elle est rangée, d'après « time.h ». Solution : décris-la aussi dans ce bloc. | Je ne connais pas la taille de ce nombre : la bibliothèque ne la dit pas. Solution : écris « int32 », le plus courant, « uint32 » s'il n'est jamais négatif, ou « int64 ». | « int[string] » ne passe pas en C : ce type n'existe que dans Gallop.
    method(Bon) inflateEnd(b: Bon, c: Bon?, d: Bon[]);
}
extern "time.h" { struct Date { annee: int; } }
let TAILLE = 3;
method main() { }
