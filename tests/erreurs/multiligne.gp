// Chaque ligne du texte est décalée au moins comme les guillemets de fin, qui sont seuls sur la leur.
let A = """Bonjour """; //! , le texte commence à la ligne suivante.
let C = """
    fin """; //! une ligne. Solution : pour les écrire dans le texte, écris
let D = """
    un
  deux //! de fin. Solution : déplace-la vers la droite, ou eux vers la gauche.
trois
    """;
let E = """
	tabulation //! de fin ne sont pas décalés par les mêmes espaces et tabulations.
    """;
let F = """
    un \ //! Je ne connais pas ce signe après
    """;
let H = """
    \q //! Je ne connais pas ce signe après
    \u{110000} //! Je ne comprends pas ce caractère Unicode. Solution : écris-le comme
    """;
method f(x: int) {
    println("""
        ${x} début
      ${x} fin //! de fin. Solution : déplace-la vers la droite, ou eux vers la gauche.
        """);
    println("""
        ${"a} //! pour fermer ce texte. Solution : ajoute-le à la fin de la ligne ; un texte de plusieurs lignes s
      suite
        ${x}
        """);
    println("""
        ${x //! pour fermer
        """);
    println("""
        ${"""
            dedans
          trop à gauche //! de fin. Solution : déplace-la vers la droite, ou eux vers la gauche.
            """} suite
        """);
    println(""""""); //! , le texte commence à la ligne suivante.
    println(x);
}
