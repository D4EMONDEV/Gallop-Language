// Le C ne tient pas ce que son annonce promet.
//! c_null_constante.gp:3:23 « RIEN » vaut null, et son type ne le permet pas.
extern "pont.c" { let RIEN: string; }

method main() {
    println(RIEN);
}
