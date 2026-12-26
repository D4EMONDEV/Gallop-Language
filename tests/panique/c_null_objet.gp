// Le C ne tient pas ce que son annonce promet.
//! « fopen » a renvoyé null, mais son résultat est « FILE » ; écrivez « FILE? »
extern "stdio.h" { class FILE; method(FILE) fopen(chemin: string, mode: string); }

method main() {
    fopen("/inexistant/a", "r");
}
