// L'utilisateur que joue pousse.c.
extern "pousse.c" {
    method pousse_touche(rang: int, touche: int, enfonce: bool, repete: bool);
    method pousse_texte(rang: int, texte: string);
    method pousse_souris(rang: int, x: double, y: double);
    method pousse_bouton(rang: int, bouton: int, enfonce: bool, x: double, y: double);
    method pousse_clic(rang: int, nombre: int, x: double, y: double);
    method pousse_molette(rang: int, y: double);
    method pousse_autre(rang: int, type: int);
    method change_taille(rang: int, largeur: int, hauteur: int);
    method(string) titre(rang: int);
    method(int) ecran(rang: int, x: int, y: int);
    method(bool) est_plein(rang: int);
    method colle(texte: string);
    method(string) copie();
}

method frappe(touche: int) { pousse_touche(0, touche, true, false); pousse_touche(0, touche, false, false); }
method clique(x: double, y: double) { pousse_bouton(0, 1, true, x, y); pousse_bouton(0, 1, false, x, y); }
