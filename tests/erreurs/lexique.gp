method main() {
    let a = “texte”; //! guillemet typographique | guillemet typographique
    let b = 12abc; //! nombre invalide
    let c = 99999999999999999999; //! entier trop grand
    let d = "\q"; //! échappement inconnu
    let j = "\é"; //! échappement inconnu
    let e = "\u{D800}"; //! échappement Unicode invalide
    let f = 1 # 2; //! caractère inattendu « # »
    let g = 0x; //! nombre invalide
    let h = 1e999; //! trop grand pour le type double
    let i = "ouverte; //! chaîne non terminée
}
