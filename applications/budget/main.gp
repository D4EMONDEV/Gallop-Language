// Mon budget. Dans ce dossier :
//
//     gallop run                          ouvre son budget
//     gallop run exemple                  une année inventée, pour essayer : rien n'est gardé
//     gallop run importer releve.csv      ajoute les lignes « date;libellé;montant » d'un relevé
//     gallop run exporter tout.csv        écrit toutes les opérations, pour un tableur
//     gallop run autre.json               ouvre un autre fichier
import app;
import commands;
import dates;
import documents;
import elements;
import exemple;
import fichier;
import modele;

method(int) main(args: string[]) {
    let app = Commands("Mon budget");
    app.command("[FICHIER]", "ouvre ce fichier .json, ou votre budget", a => {
        let fichier = a.find("FICHIER") ?? fichierHabituel();
        if (!fichier.endsWith(".json")) { throw CommandError { message: "« ${fichier} » n'est ni une commande, ni un fichier .json. « --help » montre les commandes." }; }
        return ouvrir(fichier);
    });
    app.command("exemple", "une année inventée, pour essayer : rien n'est gardé", a => ouvrir(null));
    app.command("importer RELEVE", "ajoute les lignes « date;libellé;montant » d'un relevé .csv", a => importer(a.text("RELEVE")));
    app.command("exporter TABLEAU", "écrit toutes les opérations dans un .csv, pour un tableur", a => exporter(a.text("TABLEAU")));
    return app.run(args);
}

// null : un budget inventé.
private method(int) ouvrir(chemin: string?) {
    try { montre(Document<Budget> { path: chemin }); }
    catch (e: MediaError) { eprintln("Pas de fenêtre : ${e.message}"); return 1; }
    return 0;
}

method montre(fichier: Document<Budget>) {
    let page = Page(Window("Mon budget", 1000, 700));
    var budget = nouveauBudget();
    try { budget = if (fichier.path == null) budgetDExemple(aujourdhui()) else relisLe(fichier); }
    catch (e: DocumentError) {
        let ancien = fichier.previous();
        if (!demandeLaCopie(page, e.message, ancien != null) || ancien == null || !fichier.save(ancien)) { return; }
        budget = corrige(ancien);
    }
    let app = App { page: page, fichier: fichier, calendrier: aujourdhui, budget: budget, mois: aujourdhui().debutDuMois() };
    let revenues = budget.rattrape(aujourdhui());
    if (revenues > 0 && fichier.save(budget)) { app.dis("${revenues} opération${if (revenues > 1) "s" else ""} de chaque mois ajoutée${if (revenues > 1) "s" else ""}", 5); }
    while (page.window.isOpen()) {
        app.dessine();
        page.window.show();
        page.window.waitForInput(0.4);       // rien ne bouge tout seul, sauf le curseur d'un champ qui clignote
    }
}

private method(int) importer(chemin: string) {
    let texte = readFile(chemin) ?? { eprintln("Impossible de lire ${chemin}"); return 1; };
    let fichier = Document<Budget> { path: fichierHabituel() };
    try {
        let budget = relisLe(fichier);
        let bilan = importe(budget, texte);
        if (bilan.ajoutees > 0 && !fichier.save(budget)) { eprintln("Impossible d'écrire ${fichier.path!}"); return 1; }
        println(bilan.enMots());
        return 0;
    } catch (e: DocumentError) { eprintln(e.message); return 1; }
}

private method(int) exporter(chemin: string) {
    if (fileExists(chemin)) { eprintln("${chemin} existe déjà."); return 1; }
    try {
        let budget = relisLe(Document<Budget> { path: fichierHabituel() });
        if (!writeFile(chemin, releve(budget))) { eprintln("Impossible d'écrire ${chemin}"); return 1; }
        println("${budget.operations.length} opérations écrites dans ${chemin}.");
        return 0;
    } catch (e: DocumentError) { eprintln(e.message); return 1; }
}
