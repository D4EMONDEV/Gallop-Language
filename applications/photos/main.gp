// Mes photos. Dans ce dossier :
//
//     gallop run                              ouvre le dernier dossier
//     gallop run ~/Images                     ouvre celui-ci
//     gallop run exemple                      des photos inventées, pour essayer
//     gallop run doublons ~/Images            écrit la liste des photos en double, sans rien changer
//     gallop run ranger ~/Images ~/Album      copie les photos dans ~/Album, un dossier par mois
import app;
import doublons;
import elements;
import exemple;
import french;
import lecture;
import paths;
import photo;
import reglages;
import travail;

method(int) main(args: string[]) {
    let commande = if (args.length > 0) args[0] else "";
    if (commande == "doublons" && args.length == 2) { return ecrisDoublons(longPath(args[1])); }
    if (commande == "ranger" && args.length == 3 && args[2] != "") { return copieRangee(longPath(args[1]), longPath(args[2])); }
    if (args.length > 1 || commande != "" && commande != "exemple" && !folderExists(longPath(commande))) {
        eprintln(if (args.length == 1 && commande != "doublons" && commande != "ranger") "${commande} n'est pas un dossier." else "Essayez : exemple, un dossier, doublons DOSSIER ou ranger DOSSIER DESTINATION");
        return 1;
    }
    try { ouvrir(commande); }
    catch (e: MediaError) { eprintln("Pas de fenêtre : ${e.message}"); return 1; }
    return 0;
}

private method ouvrir(commande: string) {
    let page = Page(Window("Mes photos", 1100, 720));
    let estExemple = commande == "exemple";
    let fichier = if (estExemple) null else fichierDesReglages();
    let app = App { page: page, fichier: fichier, reglages: if (fichier != null) relisReglages(fichier) else Reglages { } };
    let dossier = if (estExemple) dossierDExemple(now()) else if (commande != "") fullPath(longPath(commande)) else app.reglages.dossier;
    if (dossier != null && folderExists(dossier)) { app.ouvre(dossier); }
    while (page.window.isOpen()) {
        app.dessine();
        page.window.show();
        page.window.waitForInput(if (app.travaille()) 0.02 else 0.4);
    }
    app.ferme();
    if (estExemple) { effaceExemple(dossier!); }
}

// --- Sans fenêtre ---

private method(Lecture?) lisDossier(dossier: string) {
    if (!folderExists(dossier)) { eprintln("${dossier} n'est pas un dossier."); return null; }
    let l = lisTout(dossier);
    if (l.illisibles > 0) { eprintln(avisIllisibles(l.illisibles)); }
    return l;
}

private method(int) ecrisDoublons(dossier: string) {
    if (let l = lisDossier(dossier)) {
        let photos = l.photos.copy();
        photos.sortBy(p => p.chemin);
        let groupes = doublons(photos);
        for (let g in groupes) {
            println(g.photos[g.gardee].chemin);
            for (let p in g.enTrop()) { println("    = ${p.chemin}"); }
        }
        let enTrop = groupes.map(g => g.enTrop()).flatten();
        let suite = if (enTrop.length == 0) "aucune en double" else "${number(enTrop.length)} en trop : ${bytes(enTrop.map(p => p.taille).sum())}";
        println("${count(photos.length, "photo")}, ${suite}");
        return 0;
    }
    return 1;
}

private method(int) copieRangee(dossier: string, destination: string) {
    if (let l = lisDossier(dossier)) {
        let complete = if (destination.startsWith("/")) destination else "${fullPath(".") ?? "."}/${destination}";
        if (!createFolder(complete)) { eprintln("Impossible de créer le dossier ${complete}"); return 1; }
        let t = range(l.photos, complete, false).termine();
        println(bilan(t));
        return if (t.rates > 0) 1 else 0;
    }
    return 1;
}
