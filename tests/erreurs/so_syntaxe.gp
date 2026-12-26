// Ce qu'un bloc qui nomme une bibliothèque n'accepte pas.
extern "libz.so.1" link "z" { } //! « link » est de trop : ce bloc nomme déjà la bibliothèque
extern "/usr/lib/libz.so.1" { } //! une bibliothèque se nomme sans son dossier : c'est le système qui la cherche
extern "libz" { } //! une bibliothèque se nomme comme « libz.so.1 », et un fichier C se termine par « .h » ou « .c »
extern "libz.so.1" {
    let Z_BEST_SPEED = 1; //! une bibliothèque ne contient pas les constantes de son fichier .h : écrivez « let Z_BEST_SPEED = 1; », avec sa valeur, en dehors de ce bloc
    let Z_OK: int32 = 0; //! écrivez « let Z_OK = 1; », avec sa valeur, en dehors de ce bloc
    enum Etat { Bon } //! écrivez « let NOM = 0; » pour chacun, en dehors de ce bloc, et « int32 » pour son type
    var x: int32; //! une variable d'une bibliothèque se lit avec « let » ; Gallop ne la change pas
    let sans_type; //! « : » attendu après le nom de la constante, dont le type s'écrit toujours : let sans_type: int32;
    method(string) zlibVersion();
}
method main() { println(zlibVersion()); }
