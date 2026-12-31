//! so_null.gp:2:53 « getenv » a renvoyé null, et son type ne le permet pas.
extern "libc.so.6" or "msvcrt.dll" { method(string) getenv(nom: string); }
method main() { println(getenv("GALLOP_NOM_INCONNU")); }
