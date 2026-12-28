// Ce qu'est un paquet du registre : une archive ZIP de son dossier, dont le nom et la version sont dans gallop.toml.
//
// La commande gallop et le registre, applications/registre, se servent tous deux de ce fichier : ils ont ainsi les mêmes règles. Une archive vient
// d'Internet, et rien de ce qu'elle dit n'est cru sur parole.
import builtins;
import git;
import lexer;
import project;
import source;
import toml;
import zip;

let LARGEST_ARCHIVE = 10_000_000;       // en octets : ce qui se télécharge
let LARGEST_CONTENT = 60_000_000;       // et une fois sorti de l'archive
let MOST_FILES = 2000;
private let LONGEST_NAME = 40;
private let LONGEST_PATH = 200;

// Les noms qui ont un autre sens dans l'adresse d'une page du registre.
private let TAKEN: string[8] = ["api", "files", "gallop", "admin", "search", "login", "www", "main"];

// Pourquoi ce nom ne convient pas à un paquet du registre ; null s'il convient. Des lettres simples seulement : deux noms qui se ressemblent à
// s'y méprendre, comme « é » écrit de deux façons, ne peuvent pas désigner deux paquets.
method(string?) whyNotPackageName(name: string) {
    let isPlain = name.all(c => c >= 'a' && c <= 'z' || isDigit(c) || c == '-') && !name.contains("--");
    if (name.length < 2 || name.length > LONGEST_NAME || !isPlain || isDigit(name[0]) || name.startsWith("-") || name.endsWith("-")) {
        return "un paquet du registre s'appelle avec 2 à ${LONGEST_NAME} lettres de a à z, chiffres et « - », comme « mon-outil »";
    }
    if (CHAPTERS.contains(name) || TAKEN.contains(name)) { return "« ${name} » est un nom réservé"; }
    return null;
}

// Pourquoi ce fichier n'a rien à faire dans une archive ; null s'il convient. Il doit pouvoir s'écrire sous Linux comme sous Windows, et ne pas sortir de son
// dossier. « .git » donnerait des ordres à git, qui regarde plus tard si ce dossier a changé.
method(string?) whyNotPath(path: string) {
    let parts = (if (path.endsWith("/")) path.substring(0, path.length - 1) else path).split('/');
    for (let part in parts) {
        let stem = part.split('.')[0].toLower().trim();
        let isDevice = ["con", "prn", "aux", "nul"].contains(stem)
            || stem.length == 4 && (stem.startsWith("com") || stem.startsWith("lpt")) && isDigit(stem[3]);
        let isBad = part == "" || part.endsWith(".") || part.endsWith(" ") || part.startsWith(" ") || isDevice
            || part.toLower() is ".git" or ".gallop" or "git~1"
            || part.any(c => c < ' ' || c == '\u{7F}' || c is '\\' or ':' or '*' or '?' or '"' or '<' or '>' or '|');
        if (isBad) { return "« ${shown(path)} » n'est pas un nom de fichier permis dans un paquet"; }
    }
    return if (path.length > LONGEST_PATH) "« ${shown(path)} » est un nom de fichier trop long" else null;
}

private method(string) shown(path: string) {
    var plain = "";
    for (let c in path) { plain += if (c < ' ' || c == '\u{7F}') "?" else string(c); }
    return if (plain.length > 80) plain.substring(0, 80) + "..." else plain;
}

// Pourquoi cette archive ne peut pas être sortie dans un dossier ; null si elle convient.
method(string?) whyNotArchive(archive: Zip) {
    let names = archive.names();
    if (names.length > MOST_FILES) { return "cette archive a plus de ${MOST_FILES} fichiers"; }
    var total = 0;
    let known: string[string] = [];             // sans majuscules, comme Windows les voit
    for (let name in names) {
        let why = whyNotPath(name);
        if (why != null) { return why; }
        total += archive.size(name) ?? 0;
        if (total > LARGEST_CONTENT) { return "cette archive contient plus de ${LARGEST_CONTENT / 1_000_000} Mo"; }
        let low = (if (name.endsWith("/")) name.substring(0, name.length - 1) else name).toLower();
        if (known.contains(low)) { return "« ${shown(name)} » et « ${shown(known[low]!)} » seraient le même fichier sous Windows"; }
        known[low] = name;
    }
    // « a » ne peut pas être à la fois un fichier et le dossier de « a/b ».
    for (let low, name in known) {
        let parts = low.split('/');
        for (let i in 1..<parts.length) {
            let above = known[parts.slice(0, i).join("/")];
            if (above != null && !above.endsWith("/")) { return "« ${shown(above)} » est à la fois un fichier et un dossier"; }
        }
    }
    return null;
}

// Ce que dit le gallop.toml d'un paquet.
struct Contents {
    name: string;
    version: string;
    description: string;
    license: string;
    packages: string[string];           // ceux dont il a besoin, et leur version
}

exception BadPackage { message: string; }

private method(BadPackage) bad(message: string) { return BadPackage { message: message }; }

// Vérifie cette archive de fond en comble, et dit ce qu'elle contient. Lance une BadPackage, dont le message s'adresse à son auteur.
method(Contents) contentsOf(archive: Zip) {
    let why = whyNotArchive(archive);
    if (why != null) { throw bad(why); }
    var text: string? = null;
    try {
        for (let name in archive.names()) { archive.read(name); }       // chaque fichier est-il entier ?
        text = archive.text(PROJECT_FILE);
    } catch (e: ZipError) { throw bad(e.message); }
    let source = Source { path: PROJECT_FILE, text: text ?? { throw bad("il manque ${PROJECT_FILE} au début de l'archive"); } };
    let tables = readToml(source);
    if (source.report.errors > 0) { throw bad("${PROJECT_FILE} est mal écrit : ${source.report.messages[0].text}"); }
    let read = (name: string) => entryNamed(tables[0].entries, name)?.value?.text()?.trim() ?? "";
    let name = read("name");
    let version = read("version");
    let whyName = whyNotPackageName(name);
    if (whyName != null) { throw bad("${whyName} ; changez « name » dans ${PROJECT_FILE}"); }
    if (parseVersion(version) == null) { throw bad("« version » s'écrit avec trois nombres, comme \"1.2.0\", dans ${PROJECT_FILE}"); }
    if (!archive.contains("${wordOf(name)}.gp")) { throw bad("il manque ${wordOf(name)}.gp, le fichier que lit « import ${wordOf(name)}; »"); }
    let description = read("description");
    if (description == "") { throw bad("il manque « description » dans ${PROJECT_FILE} : une phrase qui dit à quoi sert ce paquet"); }
    if (description.length > 200 || description.any(c => c < ' ')) { throw bad("« description » tient sur une ligne, de 200 caractères au plus"); }
    let license = read("license");
    if (license.length > 60 || license.any(c => c < ' ')) { throw bad("« license » est trop long"); }
    let packages: string[string] = [];
    for (let e in tables.find(t => t.name == "packages")?.entries ?? []) {
        let wanted = e.value.text();
        if (wanted == null) { throw bad("« ${e.name} » ne vient pas du registre : un paquet du registre ne dépend que d'autres paquets du registre"); }
        if (parseVersion(wanted) == null) { throw bad("la version de « ${e.name} » s'écrit avec trois nombres, comme \"1.2.0\""); }
        packages[e.name] = wanted;
    }
    return Contents { name: name, version: version, description: description, license: license, packages: packages };
}

// --- Tests --------------------------------------------------------------------------

test "les noms des paquets du registre" {
    for (let name in ["maths", "mon-outil", "a1", "x-2-y"]) { check(whyNotPackageName(name) == null); }
    for (let name in ["", "a", "Maths", "été", "1a", "-a", "a-", "a--b", "a_b", "a b", "a/b", "a.b", "а-cyrillique", "a".alignLeft(41, 'a')]) {
        check((whyNotPackageName(name) ?? "").startsWith("un paquet du registre s'appelle avec"));
    }
    for (let name in ["math", "files", "api", "gallop"]) { check(whyNotPackageName(name) == "« ${name} » est un nom réservé"); }
}

test "les fichiers qu'une archive ne doit pas contenir" {
    for (let path in ["a.gp", "images/été.png", ".gitignore", ".github/workflows/x.yml", "a/b/", "console.gp", "comme.gp", "com10"]) { check(whyNotPath(path) == null); }
    for (let path in ["", "/a", "a//b", "../a", "a/..", "./a", "a/.git/config", ".GIT/x", ".git", "GIT~1/config", ".gallop", "a\\b", "C:x", "a\nb", "a.", "a ", "con", "NUL.txt",
        "a/com1.gp", "a*", "a?", "a|b", "a\u{0}", " a"]) { check(whyNotPath(path) != null); }
    let of = (names: string[]) => {
        let archive = Zip { };
        for (let n in names) { archive.addText(n, "x"); }
        return whyNotArchive(archive) ?? "";
    };
    check(of(["a.gp", "b/A.gp"]) == "" && of([]) == "");
    check(of(["a.gp", "A.gp"]) == "« A.gp » et « a.gp » seraient le même fichier sous Windows");
    check(of(["b/c.gp", "B"]) == "« B » est à la fois un fichier et un dossier");
    check(of((0..MOST_FILES).toArray().map(i => "f${i}")).startsWith("cette archive a plus de"));
}

private method(string) refusal(files: string[string]) {
    let archive = Zip { };
    for (let name, text in files) { archive.addText(name, text); }
    try { contentsOf(zipOf(archive.toBytes())); return ""; } catch (e: BadPackage) { return e.message; }
}

test "ce que doit contenir un paquet" {
    let toml = "name = \"mon-outil\"\nversion = \"1.2.0\"\ndescription = \"Un marteau\"\n";
    let with_ = (text: string) => refusal(["gallop.toml": text, "mon_outil.gp": ""]);
    check(with_(toml) == "");
    check(with_(toml + "license = \"MIT\"\n[packages]\nmaths = \"1.0.0\"\n") == "");
    check(refusal(["mon_outil.gp": ""]) == "il manque gallop.toml au début de l'archive");
    check(refusal(["gallop.toml": toml]).startsWith("il manque mon_outil.gp"));
    check(with_("name = ").startsWith("gallop.toml est mal écrit : "));
    check(with_(toml.replace("mon-outil", "Mon Outil")).endsWith("changez « name » dans gallop.toml"));
    check(with_(toml.replace("1.2.0", "1.2")).startsWith("« version » s'écrit avec trois nombres"));
    check(with_(toml.replace("Un marteau", " ")).startsWith("il manque « description »"));
    check(with_(toml + "[packages]\na = { git = \"https://a.b/c\", version = \"1.0.0\" }\n").startsWith("« a » ne vient pas du registre"));
    check(with_(toml + "[packages]\na = { path = \"../a\" }\n").startsWith("« a » ne vient pas du registre"));
    check(with_(toml + "[packages]\na = \"1\"\n").startsWith("la version de « a » s'écrit"));
}
