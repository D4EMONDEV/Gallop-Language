// Le C ne tient pas ce que son annonce promet.
//! c_null_rappel.gp:6:13 Le C a donné null à une fonction qui attend un « Truc ».
extern "pont.c" { class Truc; method appelle(f: (Truc) => void); }

method main() {
    appelle(t => {});
}
