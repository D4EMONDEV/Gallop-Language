// Écrit une carte d'invitation : gallop run examples/invitation.gp Zoé 2026-12-31
// Montre les textes sur plusieurs lignes, avec des guillemets, des valeurs et du décalage.

let AIDE = """
    Usage : gallop run examples/invitation.gp nom date
      nom    la personne qui invite
      date   le jour de la fête, comme 2026-12-31
    """;

method(string) carte(nom: string, jour: DateTime) {
    let reste = now().daysUntil(jour);
    return """
        +--------------------------------------+
        |${"INVITATION".alignCenter(38)}|
        +--------------------------------------+

        Bonjour !

        ${nom} t'invite à une fête le ${jour.day}/${jour.month}/${jour.year}.
          - c'est ${if (reste == 0) "aujourd'hui" else "dans ${reste} jours"} ;
          - le mot de passe est "galop".
        """;
}

method(int) main(args: string[]) {
    let jour = if (args.length == 2) args[1].toDate() else null;
    if (jour == null || now().daysUntil(jour) < 0) {
        eprintln(AIDE);
        return 1;
    }
    println(carte(args[0], jour));
    return 0;
}
