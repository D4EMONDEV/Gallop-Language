// Un premier site, pour commencer autrement que devant une page blanche : le dossier « depart », qui est dans l'exécutable.
import french;
import pages;

// Faux si le dossier contient déjà quelque chose.
method(bool) creePremierSite(dossier: string, jour: DateTime) {
    if (fileExists(dossier) || (listFolder(dossier) ?? []).length > 0) { return false; }
    let date = "${jour.year}-${jour.month.alignRight(2, '0')}-${jour.day.alignRight(2, '0')}";
    let nouvelle = """
        ---
        titre : Le premier jour
        date : ${date}
        résumé : Ce site est né un ${jour.dayName()}.
        ---

        # Le premier jour

        Une page qui a une date apparaît dans le journal, les plus récentes d'abord.

        """;
    let fichiers = [
        "site.txt": inside("depart/site.txt"), "index.md": inside("depart/index.md"), "ecrire.md": inside("depart/ecrire.md"),
        "journal/index.md": inside("depart/journal/index.md"), "images/collines.svg": inside("depart/images/collines.svg"),
    ];
    for (let dessous in ["images", "journal"]) { if (!createFolder("${dossier}/${dessous}")) { return false; } }
    for (let chemin, modele in fichiers) { if (!copyFile(modele, "${dossier}/${chemin}")) { return false; } }
    if (!writeFile("${dossier}/journal/${date}.md", nouvelle)) { return false; }
    return true;
}

test "le premier site n'a rien à corriger" {
    let d = createTempFolder()!;
    check(creePremierSite("${d}/a", date(2026, 12, 26)) && !creePremierSite("${d}/a", now()) && creePremierSite(d + "/b", date(2026, 1, 1)));
    let site = lisSite("${d}/a");
    for (let p in site.pages.values()) { site.montre(p); }
    check(site.problemes.map(p => "${p}") == [] && site.pages.length == 4 && site.pages["journal/2026-12-26.md"]!.resume == "Ce site est né un samedi.");
}
