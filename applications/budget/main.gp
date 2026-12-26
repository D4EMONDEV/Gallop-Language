// Mon budget. Dans ce dossier :
//
//     gallop run                          ouvre son budget
//     gallop run exemple                  une année inventée, pour essayer : rien n'est gardé
//     gallop run importer releve.csv      ajoute les lignes « date;libellé;montant » d'un relevé
//     gallop run exporter tout.csv        écrit toutes les opérations, pour un tableur
//     gallop run autre.json               ouvre un autre fichier
import app;
import dates;
import elements;
import exemple;
import fichier;
import modele;

method(int) main(args: string[]) {
    let commande = if (args.length > 0) args[0] else "";
    if (commande == "importer" || commande == "exporter") {
        if (args.length != 2) { eprintln("Il faut un fichier : ${commande} releve.csv"); return 1; }
        return if (commande == "importer") importer(args[1]) else exporter(args[1]);
    }
    if (args.length > 1 || commande != "" && commande != "exemple" && !commande.endsWith(".json")) {
        eprintln("Mon budget ne connaît pas « ${args.join(" ")} ». Essayez : exemple, importer releve.csv, exporter tout.csv ou un fichier .json");
        return 1;
    }
    try { ouvrir(Fichier { chemin: if (commande == "exemple") null else if (commande != "") commande else fichierHabituel() }); }
    catch (e: MediaError) { eprintln("Pas de fenêtre : ${e.message}"); return 1; }
    return 0;
}

method ouvrir(fichier: Fichier) {
    let page = Page(Window("Mon budget", 1000, 700));
    var budget = nouveauBudget();
    try { budget = if (fichier.chemin == null) budgetDExemple(aujourdhui()) else fichier.relis(); }
    catch (e: FichierIllisible) {
        let ancien = fichier.relisAncien();
        if (!demandeLaCopie(page, e.message, ancien != null) || ancien == null || !fichier.metsDeCote()) { return; }
        fichier.garde(ancien);
        budget = ancien;
    }
    let app = App { page: page, fichier: fichier, calendrier: aujourdhui, budget: budget, mois: aujourdhui().debutDuMois() };
    let revenues = budget.rattrape(aujourdhui());
    if (revenues > 0 && fichier.garde(budget)) { app.dis("${revenues} opération${if (revenues > 1) "s" else ""} de chaque mois ajoutée${if (revenues > 1) "s" else ""}", 5); }
    while (page.window.isOpen()) {
        app.dessine();
        page.window.show();
        page.window.waitForInput(0.4);       // rien ne bouge tout seul, sauf le curseur d'un champ qui clignote
    }
}

private method(int) importer(chemin: string) {
    let texte = readFile(chemin);
    if (texte == null) { eprintln("Impossible de lire ${chemin}"); return 1; }
    let fichier = Fichier { chemin: fichierHabituel() };
    try {
        let budget = fichier.relis();
        let bilan = importe(budget, texte);
        if (bilan.ajoutees > 0 && !fichier.garde(budget)) { eprintln("Impossible d'écrire ${fichier.chemin!}"); return 1; }
        println(bilan.enMots());
        return 0;
    } catch (e: FichierIllisible) { eprintln(e.message); return 1; }
}

private method(int) exporter(chemin: string) {
    if (fileExists(chemin)) { eprintln("${chemin} existe déjà."); return 1; }
    try {
        let budget = Fichier { chemin: fichierHabituel() }.relis();
        if (!writeFile(chemin, releve(budget))) { eprintln("Impossible d'écrire ${chemin}"); return 1; }
        println("${budget.operations.length} opérations écrites dans ${chemin}.");
        return 0;
    } catch (e: FichierIllisible) { eprintln(e.message); return 1; }
}
