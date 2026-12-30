// La boîte « Nouvelle partie » : contre qui, avec quelle couleur, et à quelle force.
import elements;
import partie;
import position;

enum Reponse { Attendre, Commencer, Annuler }

private let ADVERSAIRES = ["L'ordinateur", "Quelqu'un, ici"];
private let COULEURS = ["Les Blancs", "Les Noirs", "Au hasard"];
private let EXPLICATIONS = [
    "Il regarde un coup, et se trompe souvent.",
    "Il voit ce qu'il peut prendre, et se trompe encore.",
    "Il connaît des ouvertures, et rate parfois un piège.",
    "Il ne laisse plus rien traîner.",
    "Une demi-seconde par coup.",
    "Deux secondes par coup.",
    "Huit secondes par coup."
];

class Nouvelle {
    var adversaire: int = 0;
    var couleur: int = 0;
    var niveau: int = 2;

    // null à deux.
    method(int?) campDeLOrdinateur() {
        if (adversaire == 1) { return null; }
        return match (couleur) { 0 => NOIRS; 1 => BLANCS; else => random(0..1); };
    }

    method(Reponse) dessine(page: Page, niveaux: Niveau[]) {
        let w = page.window;
        let z = area(232, 130, 560, 460);
        w.rect(0, 0, w.width, w.height, rgb(24, 28, 38, 130));
        page.card(z);
        let x = z.x + 32;
        let large = z.width - 64;
        w.text(x, z.y + 26, "Nouvelle partie", 24, ink());
        w.text(x, z.y + 78, "Contre", 15, paleInk());
        adversaire = page.tabs(x - 8, z.y + 100, 36, ADVERSAIRES.copy(), adversaire);
        if (adversaire == 0) {
            w.text(x, z.y + 154, "Vous jouez", 15, paleInk());
            couleur = page.tabs(x - 8, z.y + 176, 36, COULEURS.copy(), couleur);
            w.text(x, z.y + 230, "Sa force", 15, paleInk());
            let bleu = accent();
            niveau = page.chips(x, z.y + 256, large, niveaux.map(n => n.nom), niveaux.map(n => bleu), niveau);
            w.text(x, z.y + 342, EXPLICATIONS[niveau], 15, ink());
        } else { w.text(x, z.y + 160, "Chacun son tour, sur le même ordinateur.", 15, ink()); }
        let y = z.bottom() - 62;
        if (page.button(area(z.right() - 32 - 140, y, 140, 38), "Commencer", Style.Strong) || page.wasTyped(Key.Enter)) { return Reponse.Commencer; }
        if (page.button(area(z.right() - 32 - 140 - 12 - 110, y, 110, 38), "Annuler", Style.Plain) || page.wasTyped(Key.Escape)) { return Reponse.Annuler; }
        return Reponse.Attendre;
    }
}
