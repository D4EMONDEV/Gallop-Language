// tsearch rend null à la fonction qui parcourt un arbre vide de contenu.
//! le C a donné null à une fonction qui attend « Rien » ; écrivez « Rien? »
extern "libc.so.6" {
    class Rien;
    method(int32) on_exit(f: (int32, Rien) => void, r: Rien?);
}
method main() { on_exit((code, r) => println("jamais"), null); }
