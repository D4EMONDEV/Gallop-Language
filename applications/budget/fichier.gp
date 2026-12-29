// Le fichier où le budget est gardé, et les relevés en .csv que l'on échange avec une banque ou un tableur.
import csv;
import dates;
import documents;
import french;
import modele;
import paths;

// Le budget gardé, ou un nouveau s'il n'y en a pas encore.
method(Budget) relisLe(fichier: Document<Budget>) { return corrige(fichier.read() ?? nouveauBudget()); }

// Le fichier a pu être modifié à la main : ses dates ont une heure, ou ses opérations une catégorie qui n'existe pas.
method(Budget) corrige(b: Budget) {
    for (let o in b.operations) {
        o.jour = o.jour.sansHeure();
        if (b.categorie(o.categorie) == null) {
            b.categories.push(Categorie { nom: o.categorie, couleur: b.categories.length, estRevenu: o.centimes > 0 });
        }
    }
    return b;
}

// Là où les applications rangent ce qui appartient à l'utilisateur.
method(string) fichierHabituel() { return "${dataFolder("budget")}/budget.json"; }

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
    for (let o in b.operations) { (connues[cleDe(o)] ?? 0) += 1; }
    for (let i, cases in parseCsv(texte)) {
        if (cases.all(c => c.trim() == "")) { continue; }
        let jour = parseDate(cases[0], aujourdhui());
        let centimes = if (cases.length > 2) parseEuros(cases[2]) else null;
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

private method(string) cleDe(o: Operation) { return "${o.jour.shortDate()};${o.centimes};${o.libelle.toLower()}"; }

private method(string) habituelle(b: Budget, estRevenu: bool) {
    let duGenre = b.categories.filter(c => c.estRevenu == estRevenu);
    return if (duGenre.length > 0) duGenre.last().nom else if (estRevenu) "Autres revenus" else "Autres dépenses";
}

method(string) releve(b: Budget) {
    let operations = b.operations.copy();
    operations.sortBy(o => o.jour);
    let titres = ["date", "libellé", "montant", "catégorie"];
    let lignes = operations.map(o => [o.jour.shortDate(), o.libelle, amount(o.centimes).replace("\u{a0}", ""), o.categorie]);
    return toCsv([titres] + lignes, ';');
}

test "garde un budget et le relit" {
    let chemin = "${createTempFolder()!}/sous/budget.json";
    let f = Document<Budget> { path: chemin };
    let b = relisLe(f);
    check(b.operations.length == 0 && b.categories.length == 9);
    b.operations.push(Operation { jour: date(2026, 12, 24), libelle: "Marché \"bio\"", categorie: "Courses", centimes: -4250 });
    check(f.save(b));
    check(toJson(relisLe(Document<Budget> { path: chemin })) == toJson(b));
}

test "refuse un fichier abîmé, et remet en ordre ce qu'une main a changé" {
    let chemin = "${createTempFolder()!}/b.json";
    for (let texte in ["{", "[]", "{\"version\": 2, \"categories\": [], \"operations\": []}", "{\"categories\": [{\"nom\": 3}]}"]) {
        writeFile(chemin, texte);
        try { relisLe(Document<Budget> { path: chemin }); check(false); } catch (e: DocumentError) { }
        check(readFile(chemin)! == texte);
    }
    writeFile(chemin, "{\"categories\": [], \"operations\": [{\"date\": \"2026-12-24T10:00:00\", \"libelle\": \"x\", \"categorie\": \"Neuve\", \"centimes\": -1}]}");
    let b = relisLe(Document<Budget> { path: chemin });
    check(b.categories.map(c => c.nom) == ["Neuve"] && b.operations[0].jour == date(2026, 12, 24));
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
