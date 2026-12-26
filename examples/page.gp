// Ce qu'une page web répond : son état, son titre et ses liens.
// gallop run examples/page.gp https://example.com

// Chaque morceau de texte entre `debut` et `fin`.
method(string[]) entre(texte: string, debut: string, fin: string) {
    let trouves: string[] = [];
    for (let i, morceau in texte.split(debut)) {
        if (i > 0) { trouves.push(morceau.split(fin)[0]); }
    }
    return trouves;
}

method main(args: string[]) {
    let adresse = if (args.length > 0) args[0] else "https://example.com";
    try {
        let r = httpGet(adresse);
        println("${adresse} : ${r.status}, ${r.body.length} caractères, ${r.headers["content-type"] ?? "type inconnu"}");
        for (let titre in entre(r.body, "<title>", "</title>")) { println("Titre : ${titre.trim()}"); }
        for (let lien in entre(r.body, "href=\"", "\"")) { println("  -> ${lien}"); }
    } catch (e: NetworkError) {
        println("Pas de réponse : ${e.message}");
    }
}
