// tsearch rend null à la fonction qui parcourt un arbre vide de contenu.
//! so_rappel_null.gp:7:25 Le C a donné null à une fonction qui attend un « Rien ».
extern "libc.so.6" {
    class Rien;
    method(int32) on_exit(f: (int32, Rien) => void, r: Rien?);
}
method main() { on_exit((code, r) => println("jamais"), null); }
