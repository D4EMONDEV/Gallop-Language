// Le registre des paquets, vu par la commande gallop. « gallop add maths » y trouve maths, « gallop search » le parcourt, « gallop publish » y envoie une
// version. Celui qui répond est applications/registre.
//
//     GET  /api/packages             tous les paquets : {"packages": [{"name", "description", "version"}]}
//     GET  /api/packages/maths       ses versions : {"name", "versions": [{"version", "sha256", "size", "date", "hidden", "packages"}]}
//     GET  /files/maths-1.0.0.zip    ses fichiers
//     GET  /api/me                   à qui est cette clé : {"name"}
//     POST /api/packages             une archive, avec sa clé
//
// Un refus porte un texte, {"error": "..."}, que gallop montre tel quel.
import archive;
import git;
import lexer;
import project;
import system;
import zip;

// L'adresse n'est écrite qu'ici : ni gallop.toml, ni gallop.lock ne la contiennent, et les projets n'ont donc rien à changer si elle change.
private let PLACE = "https://gallop-packages.darklash.fr";

// Le nom d'un paquet du registre, là où les autres paquets ont l'adresse de leur dépôt git.
private let MARK = "registre:";

method(bool) isRegistered(address: string) { return address.startsWith(MARK); }
method(string) registeredAddress(name: string) { return MARK + wordOf(name); }
private method(string) registeredName(address: string) { return address.substring(MARK.length); }

// D'où vient ce paquet, si ce n'est pas du registre de Gallop : un dépôt git, ou un autre registre. null s'il en vient.
method(string?) otherSource(address: string) {
    if (!isRegistered(address)) { return address; }
    return if (registryPlace() == PLACE) null else registryPlace();
}

private struct Release {
    version: string;
    sha256: string;
    isHidden: bool as "hidden" = false;     // son auteur ne la conseille plus : elle ne sert qu'à ceux qui l'ont déjà
}

private struct Index { name: string; versions: Release[]; }

struct Listed {
    name: string;
    description: string;
    version: string;

    // Parle-t-il de ce mot, en majuscules ou non ?
    method(bool) isAbout(word: string) {
        return name.toLower().contains(word.toLower()) || description.toLower().contains(word.toLower());
    }
}

private struct Catalog { packages: Listed[]; }
private struct Refusal { error: string; }
private struct Owner { name: string; }

method(string) registryPlace() {
    var place = (getEnv("GALLOP_REGISTRY") ?? "").trim();
    if (place == "") { place = PLACE; }
    while (place.endsWith("/")) { place = place.substring(0, place.length - 1); }
    return place;
}

// Ce que l'on montre d'un paquet : son adresse pour un navigateur, ou celle de son dépôt.
method(string) pageOf(address: string) { return if (isRegistered(address)) "${registryPlace()}/${registeredName(address).replace("_", "-")}" else address; }

// Une demande au registre ; null après avoir noté pourquoi dans `problems`. Sans https, n'importe qui sur le chemin pourrait changer un paquet, ou
// prendre la clé : seul un registre d'essai, sur cet ordinateur, en est dispensé.
private method(Response?) ask(verb: string, path: string, bytes: int[], headers: string[string], problems: string[]) {
    let place = registryPlace();
    let isHere = ["http://localhost", "http://127.0.0.1", "http://[::1]"].any(h => place == h || place.startsWith(h + ":") || place.startsWith(h + "/"));
    if (!place.startsWith("https://") && !isHere) { problems.push("l'adresse que donne GALLOP_REGISTRY doit commencer par « https:// »"); return null; }
    try {
        return if (verb == "GET") httpRequest(verb, place + path, "", headers) else httpRequest(verb, place + path, bytes, headers);
    } catch (e: NetworkError) {
        problems.push("le registre ${place} ne répond pas (${e.message})");
        return null;
    }
}

// Ce que dit un refus, s'il l'explique lui-même.
private method(string) refusalIn(r: Response) {
    try { return fromJson<Refusal>(r.body).error; } catch (e: JsonError) { return "le registre répond ${r.status}"; }
}

// Lit une réponse ; null après un message si ce n'en est pas une.
private method(T?) answer<T>(r: Response, read: (string) => T, problems: string[]) {
    if (r.status != 200) { problems.push(refusalIn(r)); return null; }
    try { return read(r.body); } catch (e: JsonError) { problems.push("la réponse du registre est incompréhensible"); return null; }
}

// Tous ses paquets, par ordre alphabétique.
method(Listed[]?) readCatalog(problems: string[]) {
    let r = ask("GET", "/api/packages", [], [], problems) ?? return null;
    let catalog = answer(r, text => fromJson<Catalog>(text), problems) ?? return null;
    catalog.packages.sortBy(p => p.name);
    return catalog.packages;
}

// Ses versions ; aucune s'il n'est pas dans le registre.
private method(Release[]?) releasesOf(name: string, problems: string[]) {
    let r = ask("GET", "/api/packages/${urlEncode(name)}", [], [], problems) ?? return null;
    if (r.status == 404) { return []; }
    let index = answer(r, text => fromJson<Index>(text), problems) ?? return null;
    if (wordOf(index.name) == wordOf(name)) { return index.versions; }
    problems.push("la réponse du registre est incompréhensible");
    return null;
}

// Toutes ses versions, même celles que l'on ne conseille plus.
method(string[]?) publishedVersions(name: string, problems: string[]) { return releasesOf(name, problems)?.map(r => r.version); }

// Les versions que l'on peut choisir, ou null après avoir noté pourquoi dans `problems`.
method(Version[]?) versionsAt(address: string, problems: string[]) {
    if (!isRegistered(address)) { return versionsOf(address, problems); }
    let versions: Version[] = [];
    for (let r in releasesOf(registeredName(address), problems) ?? return null) {
        let version = parseVersion(r.version);
        if (version != null && !r.isHidden) { versions.push(version); }
    }
    return versions;
}

// --- Télécharger ---

private let SUMS = ".gallop";           // dans le dossier d'un paquet : l'empreinte de son archive, puis celle de chaque fichier

// Sort cette version dans un dossier qui n'existe pas encore, et donne l'empreinte de son archive. `expected` : celle que retient gallop.lock, ou vide.
// null après avoir noté pourquoi dans `problems`, sans rien laisser derrière soi.
method(string?) unpack(address: string, version: Version, expected: string, folder: string, problems: string[]) {
    let name = registeredName(address);
    var wanted = expected;
    if (wanted == "") {
        let releases = releasesOf(name, problems) ?? return null;
        if (releases.length == 0) { problems.push("il n'est pas dans le registre"); return null; }
        let found = releases.find(r => r.version == "${version}");
        if (found == null) {
            let newest = latest(releases.filter(r => !r.isHidden && parseVersion(r.version) != null).map(r => parseVersion(r.version)!), null);
            problems.push("il n'a pas de version ${version}" + (if (newest != null) " ; la plus récente est la ${newest}" else ""));
            return null;
        }
        wanted = found.sha256;
    }
    let r = ask("GET", "/files/${name}-${version}.zip", [], [], problems) ?? return null;
    if (r.status != 200) { problems.push(refusalIn(r)); return null; }
    let bytes = r.bytes();
    let sum = sha256(bytes);
    if (sum != wanted) {
        problems.push("son contenu n'est pas celui que ${if (expected != "") LOCK_FILE else "le registre"} annonce, et une version publiée ne change jamais.\nSolution : "
            + "ne t'y fie pas, et préviens le registre");
        return null;
    }
    try {
        let archive = zipOf(bytes);
        let why = whyNotArchive(archive);
        if (why != null) { problems.push(why); return null; }
        archive.extract(folder);
        if (writeFile("${folder}/${SUMS}", "${sum}\n${sumsOf(folder)}")) { return sum; }
        problems.push("impossible d'écrire dans « ${folder} »");
    } catch (e: ZipError) { problems.push(e.message); }
    deleteWholeFolder(folder);
    return null;
}

private method(string) sumsOf(folder: string) {
    let start = "${folder}/".length;
    let paths = (listAllFiles(folder) ?? []).map(p => p.substring(start)).filter(p => p != SUMS);
    paths.sort();
    return paths.map(p => "${sha256(readBytes("${folder}/${p}") ?? [])}  ${p}\n").join("");
}

// L'empreinte de l'archive d'où vient ce dossier, avec son « / » final ; null s'il ne vient pas du registre.
method(string?) sumIn(folder: string) {
    let sum = (readFile(folder + SUMS) ?? return null).split('\n')[0];
    return if (sum.length == 64 && sum.all(c => isDigit(c) || c >= 'a' && c <= 'f')) sum else null;
}

// Ses fichiers sont-ils encore ceux de l'archive ?
method(bool) isUntouched(folder: string) {
    let text = readFile("${folder}/${SUMS}") ?? return false;
    return text.substring(min(text.length, text.split('\n')[0].length + 1)) == sumsOf(folder);
}

// --- Publier ---

method(string) keyFile() {
    let home = getEnv("HOME") ?? "";
    let config = getEnv("XDG_CONFIG_HOME") ?? "";
    return (if (config != "") "${config}/gallop" else if (ON_WINDOWS) "${getEnv("APPDATA") ?? "."}/gallop" else "${home}/.config/gallop") + "/keys";
}

// Une ligne par registre : son adresse, puis la clé. Celle d'un registre n'est jamais envoyée à un autre.
private method(string[]) otherKeys() { return (readLines(keyFile()) ?? []).filter(l => l.trim() != "" && l.split(' ')[0] != registryPlace()); }

// La clé donnée à « gallop login », ou celle de GALLOP_KEY ; vide s'il n'y en a pas.
method(string) knownKey() {
    let given = (getEnv("GALLOP_KEY") ?? "").trim();
    if (given != "") { return given; }
    let line = (readLines(keyFile()) ?? []).find(l => l.split(' ')[0] == registryPlace());
    return line?.split(' ')?.last() ?? "";
}

// Le nom de celui à qui appartient cette clé.
method(string?) ownerOf(key: string, problems: string[]) {
    if (!isKey(key)) { problems.push("ce n'est pas une clé : elle est faite de lettres et de chiffres"); return null; }
    let r = ask("GET", "/api/me", [], ["Authorization": "Bearer ${key}"], problems) ?? return null;
    return answer(r, text => fromJson<Owner>(text), problems)?.name;
}

private method(bool) isKey(text: string) { return text.length is 20..200 && text.all(c => c >= 'a' && c <= 'z' || c >= 'A' && c <= 'Z' || isDigit(c) || c == '_'); }

// Garde cette clé pour la prochaine fois, dans un fichier que les autres utilisateurs de l'ordinateur ne lisent pas.
method(bool) keepKey(key: string) {
    let path = keyFile();
    let lines = otherKeys() + ["${registryPlace()} ${key}"];
    let draft = "${path}.nouveau";
    let isSafe = createFolder(path.substring(0, path.length - "/keys".length)) && writeFile(draft, "")
        && (ON_WINDOWS || capture("chmod", ["600", draft]).isOk);
    if (isSafe && writeFile(draft, lines.join("\n") + "\n") && replaceFile(draft, path)) { return true; }
    deleteFile(draft);
    return false;
}

// L'archive de cette version, telle que git la retient à cet endroit, un commit ou une étiquette : ni un brouillon, ni un secret oublié dans le dossier n'y sont.
// null après avoir noté pourquoi dans `problems`.
method(int[]?) pack(folder: string, place: string, version: Version, problems: string[]) {
    let temp = createTempFolder() ?? { problems.push("impossible de créer un dossier temporaire ; vérifie TMPDIR"); return null; };
    let path = "${temp}/paquet.zip";
    let made = gitIn(folder, ["-c", "core.autocrlf=false", "-c", "core.eol=lf", "archive", "--format=zip", "-9", "--output=${path}", place]);
    let bytes = if (made.isOk) readBytes(path) ?? [] else [];
    deleteWholeFolder(temp);
    if (!made.isOk) { problems.push(made.problem); return null; }
    if (bytes.length > LARGEST_ARCHIVE) {
        problems.push("ce paquet pèse ${bytes.length / 1_000_000 + 1} Mo, et le registre en accepte ${LARGEST_ARCHIVE / 1_000_000}.\nSolution : écris dans .gitattributes "
            + "ce qui n'a pas à partir, comme « essais export-ignore »");
        return null;
    }
    // Le registre fait la même vérification ; ici, elle répond plus vite.
    try {
        let c = contentsOf(zipOf(bytes));
        if (c.version == "${version}") { return bytes; }
        problems.push("${PROJECT_FILE} y dit version = \"${c.version}\"");
    } catch (e: BadPackage) { problems.push(e.message); } catch (e: ZipError) { problems.push(e.message); }
    return null;
}

// Envoie cette archive ; false après avoir noté pourquoi dans `problems`.
method(bool) send(bytes: int[], key: string, problems: string[]) {
    let r = ask("POST", "/api/packages", bytes, ["Authorization": "Bearer ${key}", "Content-Type": "application/zip"], problems) ?? return false;
    if (r.status == 201) { return true; }
    problems.push(refusalIn(r));
    return false;
}

test "reconnaît une clé" {
    check(isKey("gallop_abcABC123abcABC123"));
    check(!["", "court", "avec un espace au milieu de la clé", "abcdefghijklmnopqrstu\r\nX: y", "é".alignLeft(30, 'a')].any(k => isKey(k)));
}

test "dit d'où vient un paquet, sauf du registre de Gallop" {
    check(otherSource("https://exemple.fr/zoe/couleurs") == "https://exemple.fr/zoe/couleurs");
    check(otherSource(registeredAddress("maths")) == (if (registryPlace() == PLACE) null else registryPlace()));
}
