// Le C ne tient pas ce que son annonce promet.
//! « getenv » a renvoyé null, mais son résultat est « string » ; écrivez « string? »
extern "stdlib.h" { method(string) getenv(nom: string); }

method main() {
    println(getenv("INEXISTANT"));
}
