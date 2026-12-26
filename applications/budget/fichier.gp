// Le fichier où le budget est gardé, et les relevés en .csv que l'on échange avec une banque ou un tableur.
import modele;
import montants;

// Un fichier que l'on ne peut pas lire, sans perdre ce qu'il contient.
exception FichierIllisible { message: string; }

class Fichier {
    let chemin: string?;            // null : rien n'est gardé, pour l'exemple
    private var estCopie: bool = false; // la version d'avant cette séance est déjà mise de côté
    private var connu: string? = null;  // ce qu'il contenait la dernière fois

    // Le budget gardé, ou un nouveau s'il n'y en a pas encore.
    method(Budget) relis() {
        if (let chemin = this.chemin && fileExists(chemin)) {
            connu = readFile(chemin);
            if (let texte = connu) { return comprends(chemin, texte); }
            throw FichierIllisible { message: "${chemin} ne s'ouvre pas" };
        }
        return nouveauBudget();
    }

    // Quelqu'un d'autre l'a-t-il modifié depuis ?
    method(bool) aChange() {
        return if (let chemin = this.chemin && let texte = readFile(chemin)) texte != (connu ?? "") else false;
    }

    method(string) ancien() { return "${chemin ?? ""}.ancien"; }

    // Ce qu'il contenait avant la dernière séance ; null si cela ne se lit pas non plus.
    method(Budget?) relisAncien() {
        let texte = readFile(ancien());
        if (texte == null) { return null; }
        try { return comprends(ancien(), texte); } catch (e: FichierIllisible) { return null; }
    }

    // Range à côté un fichier illisible, sans rien perdre : la version d'avant peut alors prendre sa place.
    method(bool) metsDeCote() {
        let chemin = this.chemin ?? "";
        for (let i in 1..1000) { if (moveFile(chemin, "${chemin}.illisible-${i}")) { return true; } }
        return false;
    }

    // Écrit tout, sans qu'il manque jamais un fichier entier, même si l'ordinateur s'éteint. Faux si c'est impossible.
    method(bool) garde(b: Budget) {
        let chemin = this.chemin;
        if (chemin == null) { return true; }
        createFolder(dossierDe(chemin));
        if (!estCopie && fileExists(chemin)) {
            deleteFile(ancien());
            estCopie = copyFile(chemin, ancien());
        }
        estCopie = true;
        let neuf = chemin + ".neuf";
        let texte = toJson(b, 1);
        if (!writeFile(neuf, texte) || !replaceFile(neuf, chemin)) { deleteFile(neuf); return false; }
        connu = texte;
        return true;
    }
}

private method(Budget) comprends(chemin: string, texte: string) {
    try {
        let version = parseJson(texte)["version"].toInt() ?? 0;
        if (version > 1) { throw FichierIllisible { message: "${chemin} vient d'une version plus récente de Mon budget" }; }
        let b = fromJson<Budget>(texte);
        for (let o in b.operations) {   // le fichier a pu être modifié à la main
            o.jour = o.jour.sansHeure();
            if (b.categorie(o.categorie) == null) {
                b.categories.push(Categorie { nom: o.categorie, couleur: b.categories.length, estRevenu: o.centimes > 0 });
            }
        }
        return b;
    } catch (e: JsonError) {
        throw FichierIllisible { message: "${chemin}, ${e.message}" };
    }
}

// Là où les applications rangent ce qui appartient à l'utilisateur.
method(string) fichierHabituel() {
    let donnees = getEnv("XDG_DATA_HOME") ?? "";
    let dossier = if (donnees != "") donnees else "${getEnv("HOME") ?? "."}/.local/share";
    return "${dossier}/budget/budget.json";
}

private method(string) dossierDe(chemin: string) {
    let morceaux = chemin.split("/");
    morceaux.pop();
    return if (morceaux.length == 0) "." else if (morceaux.join("") == "") "/" else morceaux.join("/");
}

// --- Relevés ---

// Ajoute les lignes d'un relevé « date;libellé;montant » ou « date;libellé;montant;catégorie », sauf celles qui sont déjà là.
struct Import {
    ajoutees: int = 0;
    dejaLa: int = 0;
    ignorees: int[] = [];       // le numéro des lignes incomprises

    method(string) enMots() {
        let fin = if (ignorees.length > 0) ", lignes incomprises : ${ignorees.map(n => "${n}").join(", ")}" else "";
        return "${ajoutees} ${if (ajoutees > 1) "opérations ajoutées" else "opération ajoutée"}, ${dejaLa} déjà là${fin}";
    }
}

method(Import) importe(b: Budget, texte: string) {
    var bilan = Import { };
    let connues: int[string] = [];
    for (let o in b.operations) { let cle = cleDe(o); connues[cle] = (connues[cle] ?? 0) + 1; }
    let separateur = if (texte.split(";").length >= texte.split(",").length) ';' else ',';
    for (let i, ligne in texte.replace("\r", "").split("\n")) {
        if (ligne.trim() == "") { continue; }
        let cases = casesDe(ligne, separateur);
        let jour = lisJour(cases[0], aujourdhui());
        let centimes = if (cases.length > 2) lisMontant(cases[2]) else null;
        if (jour == null || centimes == null) {
            if (i > 0) { bilan.ignorees.push(i + 1); }  // la première donne souvent les titres
            continue;
        }
        let libelle = cases[1].trim();
        let donnee = if (cases.length > 3) cases[3].trim() else "";
        let categorie = if (donnee != "") donnee else b.devine(libelle) ?? habituelle(b, centimes > 0);
        if (b.categorie(categorie) == null) {
            b.categories.push(Categorie { nom: categorie, couleur: b.categories.length, estRevenu: centimes > 0 });
        }
        let o = Operation { jour: jour, libelle: libelle, categorie: categorie, centimes: centimes };
        let restantes = connues[cleDe(o)] ?? 0;
        if (restantes > 0) { connues[cleDe(o)] = restantes - 1; bilan.dejaLa++; continue; }
        b.operations.push(o);
        bilan.ajoutees++;
    }
    return bilan;
}

private method(string) cleDe(o: Operation) { return "${o.jour.jourComplet()};${o.centimes};${o.libelle.toLower()}"; }

private method(string) habituelle(b: Budget, estRevenu: bool) {
    let duGenre = b.categories.filter(c => c.estRevenu == estRevenu);
    return if (duGenre.length > 0) duGenre.last().nom else if (estRevenu) "Autres revenus" else "Autres dépenses";
}

// Les cases d'une ligne. Entre guillemets, un séparateur est un signe comme un autre, et "" un seul guillemet.
private method(string[]) casesDe(ligne: string, separateur: char) {
    let cases: string[] = [""];
    var estEntre = false;
    for (let i, c in ligne) {
        if (c == '"') {
            if (!estEntre && i > 0 && ligne[i - 1] == '"') { cases[cases.length - 1] += '"'; }
            estEntre = !estEntre;
        } else if (c == separateur && !estEntre) { cases.push(""); }
        else { cases[cases.length - 1] += c; }
    }
    return cases;
}

method(string) releve(b: Budget) {
    let operations = b.operations.copy();
    operations.sortBy(o => o.jour);
    let lignes = ["date;libellé;montant;catégorie"];
    for (let o in operations) {
        lignes.push([o.jour.jourComplet(), protege(o.libelle), nombre(o.centimes).replace("\u{a0}", ""), protege(o.categorie)].join(";"));
    }
    return lignes.join("\n") + "\n";
}

private method(string) protege(texte: string) {
    return if (texte.contains(";") || texte.contains("\"")) "\"${texte.replace("\"", "\"\"")}\"" else texte;
}

test "garde un budget et le relit" {
    let dossier = createTempFolder()!;
    let f = Fichier { chemin: "${dossier}/sous/budget.json" };
    let b = f.relis();
    check(b.operations.length == 0 && b.categories.length == 9);
    b.operations.push(Operation { jour: date(2026, 12, 24), libelle: "Marché \"bio\"", categorie: "Courses", centimes: -4250 });
    check(f.garde(b) && f.garde(b) && !fileExists(f.ancien()));     // rien n'existait avant cette séance
    let relu = Fichier { chemin: f.chemin }.relis();
    check(toJson(relu) == toJson(b));

    // La séance suivante met de côté ce qu'il y avait avant elle.
    let suivante = Fichier { chemin: f.chemin };
    check(!f.aChange() && suivante.aChange());
    relu.operations.pop();
    check(suivante.garde(relu) && suivante.garde(relu));
    check(f.aChange() && !suivante.aChange() && !Fichier { chemin: null }.aChange());
    check(fromJson<Budget>(readFile(suivante.ancien())!).operations.length == 1);
    check(listFolder("${dossier}/sous")! == ["budget.json", "budget.json.ancien"]);

    // Le fichier s'abîme : la version d'avant prend sa place, et rien n'est perdu.
    writeFile(f.chemin!, "{");
    let sauvee = Fichier { chemin: f.chemin };
    let ancien = sauvee.relisAncien()!;
    check(ancien.operations.length == 1 && sauvee.metsDeCote() && sauvee.garde(ancien) && sauvee.garde(nouveauBudget()));
    check(sauvee.relisAncien()!.operations.length == 1 && sauvee.garde(ancien));
    check(Fichier { chemin: f.chemin }.relis().operations.length == 1);
    check(listFolder("${dossier}/sous")! == ["budget.json", "budget.json.ancien", "budget.json.illisible-1"]);
    writeFile(f.ancien(), "?");
    check(f.relisAncien() == null);
    for (let nom in listFolder("${dossier}/sous")!) { deleteFile("${dossier}/sous/${nom}"); }
    deleteFolder("${dossier}/sous");
    deleteFolder(dossier);
}

test "refuse un fichier abîmé sans y toucher" {
    let dossier = createTempFolder()!;
    let chemin = "${dossier}/b.json";
    for (let texte in ["{", "[]", "{\"version\": 2, \"categories\": [], \"operations\": []}", "{\"categories\": [{\"nom\": 3}]}"]) {
        writeFile(chemin, texte);
        var message = "";
        try { Fichier { chemin: chemin }.relis(); } catch (e: FichierIllisible) { message = e.message; }
        check(message.startsWith(chemin) && message.length > chemin.length + 10);
        check(readFile(chemin)! == texte);
    }
    writeFile(chemin, "{\"categories\": [], \"operations\": [{\"date\": \"2026-12-24T10:00:00\", \"libelle\": \"x\", \"categorie\": \"Neuve\", \"centimes\": -1}]}");
    let b = Fichier { chemin: chemin }.relis();
    check(b.categories.map(c => c.nom) == ["Neuve"] && b.operations[0].jour == date(2026, 12, 24));
    deleteFile(chemin);
    deleteFolder(dossier);
}

test "importe un relevé une seule fois" {
    let b = nouveauBudget();
    b.operations.push(Operation { jour: date(2026, 12, 1), libelle: "Marché", categorie: "Courses", centimes: -100 });
    let texte = "Date;Libellé;Montant\r\n01/12/2026;Marché;-1,00\r\n02/12/2026;MARCHÉ;-2,50\r\n02/12/2026;MARCHÉ;-2,50\r\n\r\n"
        + "03/12/2026;\"Pain; \"\"bio\"\"\";-3;Boulanger\r\n04/12/2026;Prime;50\r\nn'importe quoi\r\n";
    let bilan = importe(b, texte);
    check(bilan == Import { ajoutees: 4, dejaLa: 1, ignorees: [8] });
    check(bilan.enMots() == "4 opérations ajoutées, 1 déjà là, lignes incomprises : 8");
    check(b.operations.map(o => o.categorie) == ["Courses", "Courses", "Courses", "Boulanger", "Autres revenus"]);
    check(b.operations[3].libelle == "Pain; \"bio\"");
    check(importe(b, texte) == Import { ajoutees: 0, dejaLa: 5, ignorees: [8] });

    // Ce que l'on exporte s'importe ailleurs à l'identique.
    let autre = nouveauBudget();
    check(importe(autre, releve(b)).ajoutees == 5);
    check(releve(autre) == releve(b));
    check(importe(nouveauBudget(), "2026-12-01,Train,-12.50\n").ajoutees == 1);
}
