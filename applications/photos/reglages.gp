// Ce que l'application retient d'une fois sur l'autre.
import paths;
import photo;

struct Reglages {
    dossier: string? = null;            // le dernier dossier ouvert
    destination: string? = null;        // le dernier où l'on a rangé
}

method(string) fichierDesReglages() { return "${dataFolder("photos")}/reglages.json"; }

// Un fichier absent ou abîmé ne coûte que de choisir à nouveau son dossier.
method(Reglages) relisReglages(chemin: string) {
    try { return fromJson<Reglages>(readFile(chemin) ?? "{}"); } catch (e: JsonError) { return Reglages { }; }
}

method gardeReglages(chemin: string, r: Reglages) {
    if (createFolder(folderOf(chemin)) && writeFile("${chemin}.neuf", toJson(r, 4))) { replaceFile("${chemin}.neuf", chemin); }
}

test "les réglages se relisent, même abîmés" {
    let d = createTempFolder()!;
    let chemin = "${d}/a/b.json";
    check(relisReglages(chemin) == Reglages { });
    gardeReglages(chemin, Reglages { dossier: "/été" });
    check(relisReglages(chemin) == Reglages { dossier: "/été" });
    writeFile(chemin, "{");
    check(relisReglages(chemin) == Reglages { });
    runProgram("rm", ["-r", d]);
}
