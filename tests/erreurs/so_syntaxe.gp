// Ce qu'un bloc qui nomme une bibliothèque n'accepte pas.
extern "libz.so.1" link "z" { } //! « link » est de trop : ce bloc nomme déjà la bibliothèque.
extern "/usr/lib/libz.so.1" { } //! Une bibliothèque se nomme sans son dossier : c'est le système qui la cherche.
extern "libz" { } //! Je ne reconnais pas ce nom de bibliothèque. Solution : écris-le comme « libz.so.1 » ou « SDL3.dll », ou termine un fichier C par « .h » ou « .c ».
extern "libz.so.1" {
    let Z_BEST_SPEED = 1; //! Une bibliothèque ne contient pas les constantes de son fichier .h. Solution : écris « let Z_BEST_SPEED = 1; », avec sa valeur, en dehors de ce bloc.
    let Z_OK: int32 = 0; //! Une bibliothèque ne contient pas les constantes de son fichier .h. Solution : écris « let Z_OK = 1; », avec sa valeur, en dehors de ce bloc.
    enum Etat { Bon } //! Un enum du C est une suite de nombres. Solution : écris « let NOM = 0; » pour chacun, en dehors de ce bloc, et « int32 » pour son type.
    var x: int32; //! Gallop ne change pas une variable d'une bibliothèque. Solution : lis-la avec « let ».
    let sans_type; //! Il manque « : » après le nom de la constante, dont le type s'écrit toujours. Solution : écris « let sans_type: int32; ».
    method(string) zlibVersion();
}
method main() { println(zlibVersion()); }
