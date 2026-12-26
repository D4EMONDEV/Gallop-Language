// Ce que l'application retient d'une fois sur l'autre.
import photo;

struct Reglages {
    dossier: string? = null;            // le dernier dossier ouvert
    destination: string? = null;        // le dernier où l'on a rangé
}

method(string) fichierDesReglages() {
    let donnees = getEnv("XDG_DATA_HOME") ?? "";
    let dossier = if (donnees != "") donnees else "${getEnv("HOME") ?? "."}/.local/share";
    return "${dossier}/photos/reglages.json";
}

// Un fichier absent ou abîmé ne coûte que de choisir à nouveau son dossier.
method(Reglages) relisReglages(chemin: string) {
    try { return fromJson<Reglages>(readFile(chemin) ?? "{}"); } catch (e: JsonError) { return Reglages { }; }
}

method gardeReglages(chemin: string, r: Reglages) {
    if (createFolder(dossierDe(chemin)) && writeFile("${chemin}.neuf", toJson(r, 4))) { replaceFile("${chemin}.neuf", chemin); }
}

// Un chemin tel que l'écrit l'utilisateur : « ~ » est son dossier personnel.
method(string) enEntier(chemin: string) {
    let c = chemin.trim();
    let sansFin = if (c.length > 1 && c.endsWith("/")) c.substring(0, c.length - 1) else c;
    let maison = getEnv("HOME") ?? "";
    return if (maison != "" && (sansFin == "~" || sansFin.startsWith("~/"))) "${maison}${sansFin.substring(1)}" else sansFin;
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

test "un chemin peut commencer par ~" {
    let maison = getEnv("HOME") ?? "";
    check(enEntier(" ~/Images/ ") == "${maison}/Images" && enEntier("~") == maison && enEntier("/a/~b") == "/a/~b" && enEntier("/") == "/");
}
