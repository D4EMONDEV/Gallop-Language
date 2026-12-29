method main() {
    let pas = [2, -9223372036854775807];
    for (let p in pas) { println(-100 >> p); } //! decalage_droite.gp:3:34 Un décalage attend un nombre de bits positif, et tu donnes -9223372036854775807.
}
