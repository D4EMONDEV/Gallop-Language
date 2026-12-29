method main() {
    let a = “texte”; //! Ces guillemets ne sont pas ceux de Gallop. Solution : écris les textes entre | Ces guillemets ne sont pas ceux de Gallop. Solution : écris les textes entre
    let b = 12abc; //! est pas un nombre.
    let c = 99999999999999999999; //! Ce nombre est trop grand pour un
    let d = "\q"; //! Je ne connais pas ce signe après
    let j = "\é"; //! Je ne connais pas ce signe après
    let e = "\u{D800}"; //! Je ne comprends pas ce caractère Unicode. Solution : écris-le comme
    let f = 1 # 2; //! Un commentaire commence par
    let g = 0x; //! est pas un nombre.
    let h = 1e999; //! Ce nombre est trop grand pour un
    let i = "ouverte; //! pour fermer ce texte. Solution : ajoute-le à la fin de la ligne ; un texte de plusieurs lignes s
}
