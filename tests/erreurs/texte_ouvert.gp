// Un texte jamais fermé : le guillemet suivant semblerait en ouvrir un autre, à tort.
method main() {
    let s = "a //! pour fermer ce texte. Solution : ajoute-le à la fin de la ligne ; un texte de plusieurs lignes s
b";
    println(s);
}
