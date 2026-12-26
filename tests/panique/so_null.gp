//! so_null.gp:2 : « getenv » a renvoyé null, mais son résultat est « string » ; écrivez « string? »
extern "libc.so.6" { method(string) getenv(nom: string); }
method main() { println(getenv("GALLOP_NOM_INCONNU")); }
