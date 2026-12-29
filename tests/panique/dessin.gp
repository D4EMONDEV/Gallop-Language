//! dessin.gp:6:13 Personne n'attrape cette erreur : MediaError { message: "impossible de lire l'image « absente.png » : ce fichier n'existe pas" }
// L'erreur montre la ligne du programme, et non celle de la bibliothèque.
method main() {
    let c = Canvas(10, 10);
    c.clear(Color.White);
    c.image(loadImage("absente.png"), 0, 0);
}
