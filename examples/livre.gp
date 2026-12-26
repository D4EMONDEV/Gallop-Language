// Un livre d'or : un site web d'une page, où chaque visiteur laisse un mot.
// gallop run examples/livre.gp         puis ouvrir http://localhost:8080 ; Ctrl+C l'arrête

struct Mot {
    nom: string;
    texte: string;
    date: DateTime;
}

// Ce qu'un visiteur écrit s'affiche tel quel : sans cela, « <b> » deviendrait du gras, ou pire.
method(string) propre(texte: string) { return texte.replace("&", "&amp;").replace("<", "&lt;").replace("\"", "&quot;"); }

method(string) page(mots: Mot[]) {
    let lignes = mots.map(m => "<li><b>${propre(m.nom)}</b> ${propre(m.texte)} <small>${m.date}</small></li>");
    return """
        <!doctype html>
        <meta charset="utf-8">
        <title>Livre d'or</title>
        <style>body { font: 18px sans-serif; max-width: 36em; margin: 2em auto; } small { color: gray; }</style>
        <h1>Livre d'or</h1>
        <form method="post">
            <input name="nom" placeholder="Votre nom" required>
            <input name="texte" placeholder="Votre mot" size="30" required>
            <button>Signer</button>
        </form>
        <ul>${lignes.join("")}</ul>
        """;
}

method(Response) reponds(r: Request, mots: Mot[]) {
    if (r.path != "/") { return Response { status: 404, body: "Il n'y a rien ici : ${r.path}" }; }
    if (r.verb != "POST") { return Response { body: page(mots) }; }
    let champs = r.form();
    let texte = champs["texte"] ?? "";
    if (texte != "") {
        mots.push(Mot { nom: champs["nom"] ?? "Anonyme", texte: texte, date: now() });
        println("${r.host} a signé, ${mots.length} mot(s)");
    }
    // Retour à la page : l'actualiser n'enverra pas le mot une deuxième fois.
    return Response { status: 303, headers: ["Location": "/"] };
}

method main(args: string[]) {
    let port = if (args.length > 0) args[0].toInt() ?? 8080 else 8080;
    let mots: Mot[] = [];
    println("Le livre d'or est ouvert : http://localhost:${port}");
    try {
        serve("localhost", port, r => reponds(r, mots));
    } catch (e: NetworkError) {
        println("Impossible d'ouvrir le livre : ${e.message}");
    }
}
