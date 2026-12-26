// Chaque ligne du texte est décalée au moins comme les guillemets de fin, qui sont seuls sur la leur.
let A = """Bonjour """; //! le texte commence à la ligne suivante
let C = """
    fin """; //! de fin se placent seuls au début d'une ligne ; pour les écrire dans le texte
let D = """
    un
  deux //! cette ligne est moins décalée que les
trois
    """;
let E = """
	tabulation //! cette ligne et les
    """;
let F = """
    un \ //! échappement inconnu
    """;
let H = """
    \q //! échappement inconnu
    \u{110000} //! échappement Unicode invalide
    """;
method f(x: int) {
    println("""
        ${x} début
      ${x} fin //! cette ligne est moins décalée que les
        """);
    println("""
        ${"a} //! chaîne non terminée
      suite
        ${x}
        """);
    println("""
        ${x //! interpolation « ${ » non terminée : « } » manquant
        """);
    println("""
        ${"""
            dedans
          trop à gauche //! cette ligne est moins décalée que les
            """} suite
        """);
    println(""""""); //! le texte commence à la ligne suivante
    println(x);
}
