// La taille d'un nombre ne se dit que dans le bloc d'une bibliothèque, et une struct n'est rangée que d'une façon.
class C { let x: uint8[]; } //! « uint8 » dit la taille d'un nombre
method(int16) f(x: uint32?) { return 3; } //! « int16 » dit la taille d'un nombre | « uint32 » dit la taille d'un nombre
method main() { let i: int64 = 4; println(i); } //! « int64 » dit la taille d'un nombre
let N: int32 = 3; //! « int32 » dit la taille d'un nombre dans le bloc d'une bibliothèque, comme extern "libz.so.1" ; ailleurs, écrivez « int »
extern "time.h" {
    struct Date { annee: int; }
    method mktime(b: Bon?); //! elle est décrite pour la bibliothèque « libz.so.1 » ; annoncez-la aussi dans ce bloc
    method(int32) atoi(s: string); //! le compilateur C connaît déjà la taille de ce nombre : écrivez « int »
}
extern "libz.so.1" { struct Bon { a: int32; } }
extern "libc.so.6" { method qsort(f: (Date?) => void); let optind: int32; let environ: int; } //! seul le compilateur C sait comment elle est rangée | dites la taille de ce nombre
