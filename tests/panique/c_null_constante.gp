// Le C ne tient pas ce que son annonce promet.
//! « RIEN » vaut null, mais son type est « string » ; écrivez « string? »
extern "pont.c" { let RIEN: string; }

method main() {
    println(RIEN);
}
