struct Joueur { nom: string; score: int; }
method(int) meilleur(joueurs: Joueur[], rang: int) {
    let trouve = joueurs[rang];
    return trouve.score;
}
method main() {
    let equipe = [Joueur { nom: "Zoé", score: 12 }];
    for (let i in 0..2) { println(meilleur(equipe, i)); }
}
