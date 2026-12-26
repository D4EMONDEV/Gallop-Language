// Le C ne tient pas ce que son annonce promet.
//! le C a donné null au champ « nom » de « Etat » ; écrivez « string? »
extern "pont.c" { struct Etat { nom: string; } method(Etat) casse(); }

method main() {
    println(casse().nom);
}
