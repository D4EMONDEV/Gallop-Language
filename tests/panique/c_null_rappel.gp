// Le C ne tient pas ce que son annonce promet.
//! le C a donné null à une fonction qui attend « Truc » ; écrivez « Truc? »
extern "pont.c" { class Truc; method appelle(f: (Truc) => void); }

method main() {
    appelle(t => {});
}
