// Un tableau des scores, gardé dans un fichier JSON d'une partie à l'autre.
// gallop run examples/scores.gp Zoé 42

let FICHIER = "scores.json";

struct Partie {
    nom: string;
    score: int;
    jour: DateTime as "date";
    avis: string?;      // absent du fichier : null
}

method(Partie[]) relire() {
    return if (let texte = readFile(FICHIER)) fromJson<Partie[]>(texte) else [];    // [] : la première partie
}

method main(args: string[]) {
    try {
        let parties = relire();
        if (args.length >= 2) {
            let score = args[1].toInt();
            if (score == null) { println("« ${args[1]} » n'est pas un score"); return; }
            parties.push(Partie { nom: args[0], score: score, jour: now(), avis: if (args.length > 2) args[2] else null });
            writeFile(FICHIER, toJson(parties, 2));
        }
        parties.sortBy(p => -p.score);
        for (let i, p in parties) {
            println("${(i + 1).alignRight(3)}. ${p.nom.alignLeft(12)}${p.score.alignRight(6)}   ${p.avis ?? ""}");
        }
        if (parties.length == 0) { println("Aucun score : gallop run examples/scores.gp Zoé 42"); }
    } catch (e: JsonError) {
        println("${FICHIER} est abîmé, ${e.message}");
    }
}

test "une partie relue est la même" {
    let p = Partie { nom: "Zoé", score: 42, jour: date(2026, 12, 25), avis: null };
    check(fromJson<Partie>(toJson(p)) == p);
}
