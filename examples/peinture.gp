// Dessiner à la souris, choisir une couleur, et garder le résultat dans un fichier .png, choisi dans la fenêtre du système.

let COULEURS = ["Noir", "Rouge", "Orange", "Vert", "Bleu", "Gomme"];

method(Color) couleur(numero: int) {
    return match (numero) {
        0 => Color.Black;
        1 => Color.Red;
        2 => Color.Orange;
        3 => Color.Green;
        4 => Color.Blue;
        else => Color.White;
    };
}

method main() {
    let w = Window("Peinture", 800, 600);
    let feuille = Canvas(800, 540);     // le dessin, gardé à part des boutons
    feuille.clear(Color.White);
    var choix = 0;
    var taille = 6;
    var message = "";
    var x = w.mouseX;
    var y = w.mouseY;
    while (w.isOpen()) {
        if (w.isMouseDown() && y > 60 && w.mouseY > 60) { feuille.line(x, y - 60, w.mouseX, w.mouseY - 60, taille, couleur(choix)); }
        x = w.mouseX;
        y = w.mouseY;
        taille = max(1, min(taille + round(w.wheel) * 2, 60));

        w.clear(Color.LightGray);
        w.image(feuille, 0, 60);
        for (let i, titre in COULEURS) {
            if (w.button(10 + i * 72, 12, 68, 36, titre)) { choix = i; }
            if (i == choix) { w.rect(8 + i * 72, 10, 72, 40, 3, Color.DarkBlue); }
        }
        w.circle(470, 30, taille / 2.0, couleur(choix));
        try {
            if (w.button(520, 12, "Ouvrir") && let chemin = w.chooseFile(["png", "jpg"])) {
                feuille.clear(Color.White);
                feuille.image(loadImage(chemin), 0, 0);
                message = chemin;
            }
            if (w.button(620, 12, "Enregistrer") && let chemin = w.chooseNewFile("dessin.png")) {
                feuille.save(chemin);
                message = "C'est dans ${chemin}";
            }
        } catch (e: MediaError) { message = e.message; }
        w.text(10, 570, message, 18, Color.DarkGreen);
        w.show();
    }
}
