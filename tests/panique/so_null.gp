//! so_null.gp:2:37 « getenv » a renvoyé null, et son type ne le permet pas.
extern "libc.so.6" { method(string) getenv(nom: string); }
method main() { println(getenv("GALLOP_NOM_INCONNU")); }
