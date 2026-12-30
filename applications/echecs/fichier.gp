// La partie en cours, gardée d'une fois à l'autre.
import notation;
import partie;
import paths;
import position;

struct PartieGardee {
    depart: string = POSITION_DE_DEPART;
    coups: string[] = [];                       // « e2e4 », « e7e8D »
    abandon: string? = null;                    // « blancs » ou « noirs »
    ordinateur: string? = "noirs";              // ce qu'il joue, ou null si l'on est deux
    niveau: int = 2;                            // rang dans lesNiveaux()
    enBas: string = "blancs";
}

method(string) fichierHabituel() { return "${dataFolder("echecs")}/partie.json"; }

method(string) nomDuCamp(camp: int) { return if (camp == BLANCS) "blancs" else "noirs"; }
method(int?) campNomme(nom: string?) { return match (nom ?? "") { "blancs" => BLANCS; "noirs" => NOIRS; else => null; }; }

// Le fichier a pu être modifié à la main : on s'arrête au premier coup qui n'en est pas un.
method(Partie) rejoue(g: PartieGardee) {
    let partie = Partie(if (lisLaPosition(g.depart) == null) POSITION_DE_DEPART else g.depart);
    for (let texte in g.coups) { partie.joue(lisLesCases(partie.position, texte) ?? break); }
    partie.abandon = campNomme(g.abandon);
    return partie;
}
