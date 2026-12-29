// Le C ne tient pas ce que son annonce promet.
//! c_null_texte.gp:3:36 « getenv » a renvoyé null, et son type ne le permet pas.
extern "stdlib.h" { method(string) getenv(nom: string); }

method main() {
    println(getenv("INEXISTANT"));
}
