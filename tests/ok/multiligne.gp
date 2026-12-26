// Un texte entre """ occupe plusieurs lignes ; le décalage des """ de fin est retiré de chacune.
struct P { x: int; }

let AIDE = """
    Usage : jeu [nom]
      -h   cette aide
    """;
let COLLE = """
au bord
  décalé
""";
let VIDE = """
    """;

method montre(s: string) { println("[${s.replace("\n", "|").replace("\t", ">").replace("\r", "<")}] ${s.length}"); }

method lignes() {
    montre(AIDE);
    montre(COLLE);
    montre(VIDE);
    montre("""
        une seule
        """);
    montre("""

        """);
    montre("""


        """);
    montre("""
        fin de ligne

        """);
    montre("""
        a

  
            b
          
        """);                       // une ligne vide peut être plus courte, ou plus longue
    montre("""
        espaces à la fin  
        """.replace(" ", "_"));
    montre("""   
		tabulation
			plus
		""");
    montre("""
        plus à droite
      au bord
      """);
}

method signes() {
    montre("""
        "oui" ""non"" et \""" enfin ' "
        "
        """);
    montre("""
        \n\t\\ \u{1F40E} \$ $ {x} // pas un commentaire /* non plus
          décalé \\
        """.replace("\\", "/"));
    montre("""
        été 🐎
        日本 é
        """);
}

method valeurs() {
    let nom = "Zoé";
    let p = P { x: 4 };
    montre("""
        ${nom}
        ${nom}${p.x}${P { x: 2 }.x}
          ${p.x + 1} ans, ${if (p.x > 3) "grand" else "petit"} ${p}
        ${nom}

        fin ${nom}
        """);
    montre("""
        ${
    nom +   // le code n'est pas concerné par le décalage
  "!"
        } suite
        ${"a ${"b"} } \" c"} ${[1, 2, 3].map(n => {
            return "${n * 2}";
        }).join(", ")}
        """);
    montre("""
        dehors ${"""
            dedans ${nom}
              plus
            """} dehors
        """);
    montre("simple ${"""
        double
        """} simple");
    montre("a" + """
        b
        """ + "c");
    println("""
        x
        """ == "x");
}

method main() {
    lignes();
    signes();
    valeurs();
    let choix = "un\ndeux";
    println(match (choix) {
        """
            un
            deux
            """ => "trouvé";
        else => "perdu";
    });
    let ages = ["""
        clé
        """: 1];
    println(ages);
    println("""
        Fin.
        """);
}
