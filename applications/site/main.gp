// Mon site. Dans ce dossier :
//
//     gallop run nouveau ~/voyage          crée un premier site dans ce dossier
//     gallop run voir ~/voyage             le montre dans le navigateur, et le met à jour pendant que l'on écrit
//     gallop run faire ~/voyage            écrit le site fini dans ~/voyage/site
//     gallop run faire ~/voyage ~/public   ou dans un autre dossier
import apercu;
import blocs;
import ecriture;
import exemple;
import french;
import pages;
import paths;

method(int) main(args: string[]) {
    let commande = if (args.length > 0) args[0] else "";
    if (args.length < 2 || args.length > 3 || args.length == 3 && commande != "faire" || !["nouveau", "voir", "faire"].contains(commande)) {
        eprintln("""
            nouveau DOSSIER              crée un premier site dans ce dossier
            voir DOSSIER                 le montre dans le navigateur, et le met à jour pendant que l'on écrit
            faire DOSSIER [DESTINATION]  écrit le site fini, prêt à mettre en ligne
            """);
        return 1;
    }
    let dossier = sansBarre(longPath(args[1]));
    if (commande == "nouveau") { return nouveau(dossier); }
    try {
        let site = lisSite(dossier);
        if (commande == "voir") { return montreLeSite(dossier); }
        let bilan = faisLeSite(site, if (args.length == 3) sansBarre(longPath(args[2])) else "${dossier}/${SORTIE}");
        for (let p in site.problemes) { eprintln("${p}"); }
        println("${count(bilan.pages, "page")} et ${count(bilan.fichiers, "autre fichier")} dans ${bilan.dossier}${if (site.problemes.length > 0) ", ${count(site.problemes.length, "problème")} à corriger" else ""}");
        return 0;
    }
    catch (e: SiteAbsent) { eprintln(e.message); }
    catch (e: Refus) { eprintln(e.message); }
    return 1;
}

private method(int) nouveau(dossier: string) {
    if (!creePremierSite(dossier, now())) { eprintln("Impossible : ${dossier} n'est pas vide, ou ne peut pas être créé."); return 1; }
    println("Un premier site est prêt dans ${dossier}. La commande « voir » le montre dans le navigateur.");
    return 0;
}

private method(string) sansBarre(chemin: string) { return if (chemin.length > 1 && chemin.endsWith("/")) chemin.substring(0, chemin.length - 1) else chemin; }
