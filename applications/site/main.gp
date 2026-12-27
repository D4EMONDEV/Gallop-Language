// Mon site. Dans ce dossier :
//
//     gallop run nouveau ~/voyage          crée un premier site dans ce dossier
//     gallop run voir ~/voyage             le montre dans le navigateur, et le met à jour pendant que l'on écrit
//     gallop run faire ~/voyage            écrit le site fini dans ~/voyage/site
//     gallop run faire ~/voyage ~/public   ou dans un autre dossier
import apercu;
import commands;
import ecriture;
import exemple;
import french;
import pages;
import paths;

method(int) main(args: string[]) {
    let app = Commands("Mon site");
    app.command("nouveau DOSSIER", "crée un premier site dans ce dossier", a => nouveau(chemin(a.text("DOSSIER"))));
    app.command("voir DOSSIER", "le montre dans le navigateur, et le met à jour pendant que l'on écrit", a => voir(chemin(a.text("DOSSIER"))));
    app.command("faire DOSSIER [DESTINATION]", "écrit le site fini, prêt à mettre en ligne", a => {
        let dossier = chemin(a.text("DOSSIER"));
        return faire(dossier, if (let ailleurs = a.find("DESTINATION")) chemin(ailleurs) else "${dossier}/${SORTIE}");
    });
    try { return app.run(args); }
    catch (e: SiteAbsent) { eprintln(e.message); }
    catch (e: Refus) { eprintln(e.message); }
    return 1;
}

private method(int) voir(dossier: string) {
    lisSite(dossier);           // mieux vaut le dire tout de suite s'il n'y a rien à montrer
    return montreLeSite(dossier);
}

private method(int) faire(dossier: string, destination: string) {
    let site = lisSite(dossier);
    let bilan = faisLeSite(site, destination);
    for (let p in site.problemes) { eprintln("${p}"); }
    println("${count(bilan.pages, "page")} et ${count(bilan.fichiers, "autre fichier")} dans ${bilan.dossier}${if (site.problemes.length > 0) ", ${count(site.problemes.length, "problème")} à corriger" else ""}");
    return 0;
}

private method(int) nouveau(dossier: string) {
    if (!creePremierSite(dossier, now())) { eprintln("Impossible : ${dossier} n'est pas vide, ou ne peut pas être créé."); return 1; }
    println("Un premier site est prêt dans ${dossier}. La commande « voir » le montre dans le navigateur.");
    return 0;
}

// Sans « ~ », ni « / » à la fin.
private method(string) chemin(donne: string) {
    let long = longPath(donne);
    return if (long.length > 1 && long.endsWith("/")) long.substring(0, long.length - 1) else long;
}
