// Le C ne tient pas ce que son annonce promet.
//! c_null_objet.gp:3:45 « fopen » a renvoyé null, et son type ne le permet pas.
extern "stdio.h" { class FILE; method(FILE) fopen(chemin: string, mode: string); }

method main() {
    fopen("/inexistant/a", "r");
}
