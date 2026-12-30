// L'ordinateur contre lui-même : de quoi vérifier que chaque niveau bat le précédent.
import cerveau;
import notation;
import ouvertures;
import partie;
import position;

struct Score { gagnees: int = 0; nulles: int = 0; perdues: int = 0; }

// Une partie entière ; 2 si `a` gagne, 1 si elle est nulle, 0 sinon. Les premiers coups sont tirés au hasard dans les ouvertures.
method(int) unePartie(a: Reglage, b: Reglage, aJoueLesBlancs: bool) {
    let partie = Partie(POSITION_DE_DEPART);
    let connues = lesOuvertures();
    while (partie.coups.length < 6 && let nom = coupHabituel(connues, partie.noms)) { partie.joue(lisLeCoup(partie.position, nom, FRANCAIS)!); }
    while (partie.fin() == null && partie.coups.length < 300) {
        let reglage = if ((partie.position.trait == BLANCS) == aJoueLesBlancs) a else b;
        partie.joue(reflechis(partie.position, reglage, null).coup);
    }
    return match (partie.fin()) { Mat(g) => if ((g == BLANCS) == aJoueLesBlancs) 2 else 0; else => 1; };
}

method(Score) duel(a: Reglage, b: Reglage, parties: int) {
    let points = (0..<parties).parallelMap(i => unePartie(a, b, i % 2 == 0));
    return Score { gagnees: points.filter(p => p == 2).length, nulles: points.filter(p => p == 1).length, perdues: points.filter(p => p == 0).length };
}
