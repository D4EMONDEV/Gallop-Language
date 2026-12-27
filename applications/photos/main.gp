// Mes photos. Dans ce dossier :
//
//     gallop run                              ouvre le dernier dossier
//     gallop run ~/Images                     ouvre celui-ci
//     gallop run exemple                      des photos inventées, pour essayer
//     gallop run doublons ~/Images            écrit la liste des photos en double, sans rien changer
//     gallop run ranger ~/Images ~/Album      copie les photos dans ~/Album, un dossier par mois
import app;
import commands;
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
    let app = Commands("Mes photos");
    app.command("[DOSSIER]", "ouvre ce dossier, ou le dernier", a => {
        let dossier = a.find("DOSSIER");
        if (dossier != null && !folderExists(longPath(dossier))) { throw CommandError { message: "${dossier} n'est pas un dossier." }; }
        return ouvrir(dossier, false);
    });
    app.command("exemple", "des photos inventées, pour essayer", a => ouvrir(null, true));
    app.command("doublons DOSSIER", "écrit la liste des photos en double, sans rien changer", a => ecrisDoublons(longPath(a.text("DOSSIER"))));
    app.command("ranger DOSSIER DESTINATION", "copie les photos dans DESTINATION, un dossier par mois",
        a => copieRangee(longPath(a.text("DOSSIER")), longPath(a.text("DESTINATION"))));
    return app.run(args);
}

private method(int) ouvrir(choisi: string?, estExemple: bool) {
    try { montre(Page(Window("Mes photos", 1100, 720)), choisi, estExemple); }
    catch (e: MediaError) { eprintln("Pas de fenêtre : ${e.message}"); return 1; }
    return 0;
}

private method montre(page: Page, choisi: string?, estExemple: bool) {
    let fichier = if (estExemple) null else fichierDesReglages();
    let app = App { page: page, fichier: fichier, reglages: if (fichier != null) relisReglages(fichier) else Reglages { } };
    let dossier = if (estExemple) dossierDExemple(now()) else if (choisi != null) fullPath(longPath(choisi)) else app.reglages.dossier;
    if (dossier != null && folderExists(dossier)) { app.ouvre(dossier); }
    while (page.window.isOpen()) {
        app.dessine();
        page.window.show();
        page.window.waitForInput(if (app.travaille()) 0.02 else 0.4);
    }
    app.ferme();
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
