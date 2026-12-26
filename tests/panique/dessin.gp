//! dessin.gp:6 :
// L'erreur montre la ligne du programme, et non celle de la bibliothèque.
method main() {
    let c = Canvas(10, 10);
    c.clear(Color.White);
    c.image(loadImage("absente.png"), 0, 0);
}
