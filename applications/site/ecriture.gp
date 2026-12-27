// Écrit le site fini : une page .html par texte, et tout le reste copié tel quel.
import modele;
import pages;
import paths;

exception Refus { message: string; }

private let NOTE = ".mon-site";      // dans un dossier fait par ce programme, et que lui seul peut donc remplacer

struct Bilan { pages: int; fichiers: int; dossier: string; }

// Tout se prépare à côté : l'ancien site reste entier jusqu'à ce que le nouveau soit prêt.
method(Bilan) faisLeSite(site: Site, vers: string) {
    if (fileExists(vers)) { throw Refus { message: "${vers} est un fichier." }; }
    let occupe = listFolder(vers);
    if (occupe != null && occupe.length > 0 && !fileExists("${vers}/${NOTE}")) {
        throw Refus { message: "${vers} contient déjà autre chose qu'un site fait par ce programme ; choisissez un autre dossier." };
    }
    let brouillon = createTempFolder() ?? throw Refus { message: "Impossible de créer un dossier provisoire ; vérifiez TMPDIR." };
    let neuf = "${brouillon}/site";
    let ecris = (chemin: string, texte: string) => {
        if (!createFolder(folderOf("${neuf}/${chemin}")) || !writeFile("${neuf}/${chemin}", texte)) { throw Refus { message: "Impossible d'écrire ${chemin} (disque plein ?)." }; }
    };
    for (let p in site.pages.values()) { ecris(p.sortie(), site.montre(p)); }
    for (let chemin in site.fichiers.keys()) {
        createFolder(folderOf("${neuf}/${chemin}"));
        if (!copyFile("${site.dossier}/${chemin}", "${neuf}/${chemin}")) { throw Refus { message: "Impossible de copier ${chemin}." }; }
    }
    if (!site.fichiers.contains(STYLE)) { ecris(STYLE, feuilleDeStyle()); }
    ecris(NOTE, "Ce dossier est refait à chaque fois par « Mon site » : ne rien y ranger.\n");

    if (occupe != null && !deleteWholeFolder(vers)) { throw Refus { message: "Impossible de remplacer ${vers} ; vérifiez vos droits." }; }
    if (folderOf(vers) != "" && !createFolder(folderOf(vers)) || !moveFolder(neuf, vers)) { throw Refus { message: "Impossible d'écrire dans ${vers} ; vérifiez vos droits." }; }
    return Bilan { pages: site.pages.length, fichiers: site.fichiers.length, dossier: vers };
}

test "écrit un site, le refait, et ne remplace rien d'autre" {
    let d = createTempFolder()!;
    createFolder("${d}/s/images");
    writeFile("${d}/s/index.md", "# A\n![i](images/a.png)");
    writeFile("${d}/s/vieux.md", "# V");
    writeBytes("${d}/s/images/a.png", [1, 200, 3]);
    let fais = (vers: string) => {
        try { let b = faisLeSite(lisSite("${d}/s"), vers); return "${b.pages} ${b.fichiers}"; } catch (e: Refus) { return e.message.replace(d, "D"); }
    };
    check(fais("${d}/s/site") == "2 1");
    check(listAllFiles("${d}/s/site")!.map(f => f.substring(d.length + 8)) == [".mon-site", "images/a.png", "index.html", "style.css", "vieux.html"]);
    check(readBytes("${d}/s/site/images/a.png")! == [1, 200, 3]);
    deleteFile("${d}/s/vieux.md");
    writeFile("${d}/s/style.css", "p { }");
    check(fais("${d}/s/site") == "1 2" && !fileExists("${d}/s/site/vieux.html") && readFile("${d}/s/site/style.css") == "p { }");

    createFolder("${d}/autre/vide");
    check(fais("${d}/autre") == "D/autre contient déjà autre chose qu'un site fait par ce programme ; choisissez un autre dossier.");
    check(folderExists("${d}/autre/vide") && fais("${d}/autre/vide") == "1 2" && fais("${d}/loin/de/tout") == "1 2");
    check(fais("${d}/s/index.md") == "D/s/index.md est un fichier.");
}
