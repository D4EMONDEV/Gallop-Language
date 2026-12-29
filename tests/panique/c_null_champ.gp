// Le C ne tient pas ce que son annonce promet.
//! c_null_champ.gp:3:33 Le C a donné null au champ « nom » de « Etat ».
extern "pont.c" { struct Etat { nom: string; } method(Etat) casse(); }

method main() {
    println(casse().nom);
}
