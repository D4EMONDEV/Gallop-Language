// La taille d'un nombre ne se dit que dans le bloc d'une bibliothèque, et une struct n'est rangée que d'une façon.
class C { let x: uint8[]; } //! « uint8 » ne sert que dans le bloc d'une bibliothèque, comme « extern "libz.so.1" ». Solution : ailleurs, écris « int ».
method(int16) f(x: uint32?) { return 3; } //! « int16 » ne sert que dans le bloc d'une bibliothèque, comme « extern "libz.so.1" ». Solution : ailleurs, écris « int ». | « uint32 » ne sert que dans le bloc d'une bibliothèque, comme « extern "libz.so.1" ». Solution : ailleurs, écris « int ».
method main() { let i: int64 = 4; println(i); } //! « int64 » ne sert que dans le bloc d'une bibliothèque, comme « extern "libz.so.1" ». Solution : ailleurs, écris « int ».
let N: int32 = 3; //! « int32 » ne sert que dans le bloc d'une bibliothèque, comme « extern "libz.so.1" ». Solution : ailleurs, écris « int ».
extern "time.h" {
    struct Date { annee: int; }
    method mktime(b: Bon?); //! « Bon? » ne passe pas en C : elle est décrite pour la bibliothèque « libz.so.1 ». Solution : annonce-la aussi dans ce bloc.
    method(int32) atoi(s: string); //! Le compilateur C connaît déjà la taille de ce nombre. Solution : écris « int ».
}
extern "libz.so.1" { struct Bon { a: int32; } }
extern "libc.so.6" { method qsort(f: (Date?) => void); let optind: int32; let environ: int; } //! Je ne connais pas la taille de ce nombre : la bibliothèque ne la dit pas. Solution : écris « int32 », le plus courant, « uint32 » s'il n'est jamais négatif, ou « int64 ». | « (Date?) => void » ne passe pas en C : seul le compilateur C sait comment elle est rangée, d'après « time.h ». Solution : décris-la aussi dans ce bloc.
