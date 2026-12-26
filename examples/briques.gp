// Un casse-briques. Flèches ou souris pour bouger la raquette, Espace pour lancer la balle, Échap pour quitter.

let LARGEUR = 640;
let HAUTEUR = 480;
let COLONNES = 10;
let RAYON = 8.0;

struct Brique {
    x: int;
    y: int;
    couleur: Color;
}

class Partie {
    var briques: Brique[] = [];
    var raquette: double = LARGEUR / 2;     // son milieu
    var x: double = 0;
    var y: double = 0;
    var vx: double = 0;                     // en pixels par seconde
    var vy: double = 0;
    var estLancee: bool = false;
    var vies: int = 3;
    var points: int = 0;

    constructor() {
        let couleurs = [Color.Red, Color.Orange, Color.Gold, Color.Green, Color.Blue];
        for (let ligne, couleur in couleurs) {
            for (let colonne in 0..<COLONNES) { briques.push(Brique { x: 5 + colonne * 63, y: 50 + ligne * 24, couleur: couleur }); }
        }
    }

    method(bool) estFinie() { return vies == 0 || briques.length == 0; }

    method lance() {
        if (estLancee) { return; }
        estLancee = true;
        vx = random(-150..150);
        vy = -330;
    }

    method avance(temps: double) {
        if (!estLancee) { x = raquette; y = HAUTEUR - 40 - RAYON; return; }
        x += vx * temps;
        y += vy * temps;
        if (x < RAYON) { vx = abs(vx); }
        if (x > LARGEUR - RAYON) { vx = -abs(vx); }
        if (y < RAYON) { vy = abs(vy); }
        // Plus la balle touche loin du milieu de la raquette, plus elle part de côté.
        if (vy > 0 && y > HAUTEUR - 40 - RAYON && y < HAUTEUR - 25 && abs(x - raquette) < 50 + RAYON) {
            vx = (x - raquette) * 6;
            vy = -abs(vy) * 1.02;
        }
        if (y > HAUTEUR + 20) { vies--; estLancee = false; }
        casse();
    }

    method casse() {
        for (let i, b in briques) {
            if (x < b.x - RAYON || x > b.x + 60 + RAYON || y < b.y - RAYON || y > b.y + 20 + RAYON) { continue; }
            if (x < b.x || x > b.x + 60) { vx = -vx; } else { vy = -vy; }
            points += 10;
            briques.removeAt(i);
            return;
        }
    }

    method dessine(w: Window) {
        w.clear(rgb(24, 28, 40));
        for (let b in briques) { w.roundRect(b.x, b.y, 60, 20, 4, b.couleur); }
        w.roundRect(raquette - 50, HAUTEUR - 40, 100, 12, 6, Color.White);
        w.circle(x, y, RAYON, Color.LightBlue);
        w.text(10, 10, "Points : ${points}", 20, Color.White);
        for (let i in 1..vies) { w.text(LARGEUR - 10 - i * 25, 10, "♥", 22, Color.Pink); }
        if (estFinie()) { titre(w, if (vies == 0) "Perdu !" else "Gagné !"); }
        else if (!estLancee) { titre(w, "Espace pour lancer"); }
    }

    method titre(w: Window, texte: string) { w.text((LARGEUR - w.textWidth(texte, 36)) / 2, 260, texte, 36, Color.White); }
}

method main() {
    let w = Window("Casse-briques", LARGEUR, HAUTEUR);
    var partie = Partie();
    var souris = w.mouseX;
    while (w.isOpen()) {
        if (w.isDown(Key.Left)) { partie.raquette -= 500 * w.elapsed; }
        if (w.isDown(Key.Right)) { partie.raquette += 500 * w.elapsed; }
        if (w.mouseX != souris) { souris = w.mouseX; partie.raquette = souris; }
        partie.raquette = max(50, min(partie.raquette, LARGEUR - 50));
        if (w.wasPressed(Key.Space) || w.wasClicked()) { if (partie.estFinie()) { partie = Partie(); } else { partie.lance(); } }
        if (w.wasPressed(Key.F11)) { w.isFullScreen = !w.isFullScreen; }
        if (w.wasPressed(Key.Escape)) { w.close(); }
        if (!partie.estFinie()) { partie.avance(w.elapsed); }
        partie.dessine(w);
        w.show();
    }
}
