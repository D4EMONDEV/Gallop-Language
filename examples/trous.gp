// Une histoire à trous : gallop run examples/trous.gp Zoé
// Montre un texte sur plusieurs lignes, replace, qui remplace partout, et replaceFirst, qui remplit un trou après l'autre.

let TROU = "___";
let HISTOIRE = """
    Ce matin, {nom} a trouvé ___ dans sa baignoire.
    Sans hésiter, {nom} a pris ___ et a couru vers ___.
    « Quelle journée ! » a dit {nom}, avant de manger ___.
    """;

struct Question {
    texte: string;
    idees: string[];        // si l'on ne répond rien

    method(string) pose() {
        let reponse = (readLine("${texte} : ") ?? "").trim();
        return if (reponse == "") idees.pick() else reponse;
    }
}

method main(args: string[]) {
    let questions = [
        Question { texte: "Un animal (un chat)", idees: ["un hippopotame", "une girafe", "trois canards"] },
        Question { texte: "Un objet (une clé)", idees: ["une louche", "un parapluie", "un trombone"] },
        Question { texte: "Un lieu (la plage)", idees: ["la bibliothèque", "le volcan", "la fête foraine"] },
        Question { texte: "Un plat (une soupe)", idees: ["une choucroute", "un sorbet au poireau", "dix crêpes"] }
    ];
    println("Réponds aux questions, ou appuie sur Entrée pour laisser faire le hasard.");

    var histoire = HISTOIRE.replace("{nom}", if (args.length > 0) args[0] else "Camille");
    for (let question in questions) { histoire = histoire.replaceFirst(TROU, question.pose()); }
    println("\n${histoire}");
}
