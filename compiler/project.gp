// Un projet : un dossier avec un gallop.toml, et les paquets dont il a besoin.
//
// Un paquet est un dossier de cet ordinateur, ou un dépôt git. Une version d'un dépôt est téléchargée dans packages/, que git
// ignore ; gallop.lock, lui, se garde : il retient la version et le commit de chacun, pour que tout le monde ait les mêmes.
import externs;
import git;
import lexer;
import source;
import toml;

let PROJECT_FILE = "gallop.toml";
let LOCK_FILE = "gallop.lock";
private let LOCK_START = """
    # Écrit par gallop, qui le met à jour lui-même : les paquets exacts de ce projet.
    # Gardez-le dans git, pour que tout le monde ait les mêmes.
    """;

// Un dossier d'où partent des imports : celui du programme, ou celui d'un paquet.
class Package {
    let rank: int = 0;              // sa place dans la liste des paquets ; 0 pour le projet
    let folder: string;             // avec son « / » final ; vide pour le dossier courant
    let address: string = "";       // son dépôt git ; vide s'il vient de cet ordinateur
    var askedBy: string = "";       // le nom de celui qui en a demandé cette version
    var name: string = "";          // mon-jeu
    var version: Version? = null;
    var commit: string = "";
    var source: Source? = null;     // son gallop.toml
    var needs: Need[] = [];
    var isMissing: bool = false;    // pas encore téléchargé

    // Ce que « import couleurs; » lit dans le paquet couleurs.
    method(string) entryFile() { return "${wordOf(name)}.gp"; }

    // Le fichier que désignent ces mots après « import » : le premier est le nom de ce paquet.
    method(string) pathOf(words: string[]) {
        return folder + (if (words.length == 1) entryFile() else words.slice(1).join("/") + ".gp");
    }

    method(Need?) need(word: string) { return needs.find(n => n.word == word); }
}

// Une ligne de [packages].
class Need {
    let word: string;               // celui qui s'écrit après « import »
    let entry: TomlEntry;
    let address: string;            // vide si c'est un dossier
    let path: string;
    let version: Version?;
    var isMet: bool = false;        // gallop s'en est occupé
    var rank: int? = null;          // sa place dans la liste des paquets ; null après une erreur
}

// Un paquet de gallop.lock. `folder` : son nom dans packages/.
struct Lock {
    folder: string;
    address: string;
    version: Version;
    commit: string;
}

// Un dépôt téléchargé avant de savoir s'il servira.
struct Fetched {
    folder: string;
    address: string;
    version: Version;
}

method(bool) isProjectFile(path: string) { return path.endsWith(".toml") || path.endsWith(".lock"); }

// mon-jeu -> mon_jeu, qui peut s'écrire dans un programme.
method(string) wordOf(name: string) { return name.replace("-", "_"); }

method(bool) isProjectName(name: string) {
    if (name == "" || isDigit(name[0])) { return false; }
    for (let c in name) { if (!isInName(c) && c != '-') { return false; } }
    return name[0] != '-';
}

// Le dossier du projet qui contient ce fichier ou ce dossier, s'il y en a un.
method(string?) projectAround(path: string) {
    var folder = path.substring(0, path.length - path.split('/').pop().length);
    for (let i in 1..MAX_DEPTH) {
        if (fileExists(folder + PROJECT_FILE)) { return folder; }
        if (folder == "/") { return null; }
        folder = parentOf(folder);
    }
    return null;
}

private let MAX_DEPTH = 40;

private method(string) parentOf(folder: string) {
    if (folder == "" || folder.endsWith("../")) { return "../${folder}"; }
    let parts = folder.split('/');
    parts.pop();
    return folder.substring(0, folder.length - parts.pop().length - 1);
}

// Les fichiers .gp du projet, sauf ses paquets et les projets qu'il contient.
private method addFiles(folder: string, found: string[], depth: int) {
    for (let name in listFolder(if (folder == "") "." else folder) ?? []) {
        let path = folder + name;
        if (name.startsWith(".")) { continue; }
        if (name.endsWith(".gp") && fileExists(path)) { found.push(path); }
        else if (depth < MAX_DEPTH && folderExists(path) && !fileExists("${path}/${PROJECT_FILE}") && name != "packages") {
            addFiles("${path}/", found, depth + 1);
        }
    }
}

class Project {
    let folder: string;             // avec son « / » final ; vide pour le dossier courant
    let report: Report;
    let canDownload: bool = true;   // un éditeur ne télécharge rien
    let packages: Package[] = [];   // le premier est le projet lui-même
    let locks: Lock[] = [];
    let forgotten: string[] = [];   // les dépôts dont gallop.lock ne compte plus : « gallop update couleurs »
    var acceptsMoved: bool = false; // une étiquette peut avoir changé de commit : « gallop update »
    let fetched: Fetched[] = [];
    var tables: TomlTable[] = [];   // celles de son gallop.toml

    method(Package) root() { return packages[0]; }

    method(string[]) files() {
        let found: string[] = [];
        addFiles(folder, found, 0);
        return found;
    }

    // Le fichier que désigne un import écrit dans l'un de ses fichiers.
    method(string) pathOf(name: string) {
        let words = name.split('.');
        let rank = root().need(words[0])?.rank;
        return if (rank != null) packages[rank].pathOf(words) else "${folder}${words.join("/")}.gp";
    }

    // Le fichier principal : main.gp, ou celui qui porte le nom du projet.
    method(string?) mainFile() {
        return [folder + "main.gp", folder + root().entryFile()].find(path => fileExists(path));
    }

    // Un dossier sans gallop.toml.
    method loadPlain() { packages.push(Package { folder: folder }); }

    method load() {
        let path = folder + PROJECT_FILE;
        let text = readFile(path);
        if (text == null) { eprintln("gallop: ${readProblem(path)}"); report.errors++; loadPlain(); return; }
        load(text);
    }

    // `text` : celui de gallop.toml, qui n'est peut-être pas encore écrit.
    method load(text: string) {
        let before = report.errors;
        loadPlain();
        read(root(), Source { path: folder + PROJECT_FILE, text: text, report: report });
        readLocks();
        if (report.errors > before) { return; }
        var isDone = false;
        while (!isDone) { // un paquet en demande d'autres, et une version plus récente aussi
            isDone = true;
            for (var i = 0; i < packages.length; i++) {
                for (let n in packages[i].needs) { if (!n.isMet) { isDone = false; meet(packages[i], n); } }
            }
        }
        if (canDownload && report.errors == before) { settle(); }
    }

    // --- Lire gallop.toml ---

    method read(p: Package, source: Source) {
        let before = report.errors;
        p.source = source;
        let read = readToml(source);
        if (p == root()) { tables = read; }
        if (report.errors > before) { return; }
        for (let e in read[0].entries) {
            let text = e.value.text() ?? "";
            match (e.name) {
                "name" => {
                    if (isProjectName(text)) { p.name = text; }
                    else { source.error(e.value.span, "un nom de projet s'écrit avec des lettres, des chiffres et « - », comme \"mon-jeu\""); }
                }
                "version" => {
                    let version = parseVersion(text);
                    if (version == null) { source.error(e.value.span, "une version s'écrit avec trois nombres, comme \"1.2.0\""); }
                    else if (p.address == "") { p.version = version; }
                }
                "description", "author", "authors", "license" => {}
                else => { if (p == root()) { source.warning(e.span, "« ${e.name} » ne sert à rien ici ; gallop lit « name », « version » et [packages]"); } }
            }
        }
        for (let i, t in read) {
            if (t.name == "packages") { for (let e in t.entries) { addNeed(p, source, e); } }
            else if (i > 0 && p == root()) { source.warning(t.span, "le titre [${t.name}] ne sert à rien ici ; gallop lit [packages]"); }
        }
    }

    method addNeed(p: Package, source: Source, e: TomlEntry) {
        let model = "${e.name} = { git = \"https://...\", version = \"1.2.0\" }";
        let given = e.value.entries();
        if (given == null) { source.error(e.value.span, "écrivez d'où vient ce paquet : ${model}"); return; }
        if (wordOf(e.name) != e.name || !isProjectName(e.name)) {
            source.error(e.span, "« ${e.name} » ne peut pas s'écrire après « import » ; "
                + (if (isProjectName(e.name)) "appelez ce paquet ${wordOf(e.name)}" else "un nom contient des lettres, des chiffres et « _ »"));
            return;
        }
        for (let one in given) {
            if (!["git", "version", "path"].contains(one.name)) {
                source.error(one.span, "« ${one.name} » est inconnu ici ; un paquet a « git » et « version », ou « path »");
                return;
            }
            if (one.value.text() == null) { source.error(one.value.span, "texte attendu, entre guillemets"); return; }
        }
        let address = entryNamed(given, "git");
        let path = entryNamed(given, "path");
        let version = entryNamed(given, "version");
        if (address == null && path == null) { source.error(e.value.span, "écrivez d'où vient ce paquet : ${model}"); return; }
        if (address != null && path != null) { source.error(path.span, "un paquet vient d'un dépôt git ou d'un dossier, pas des deux"); return; }
        if (path != null && version != null) { source.error(version.span, "un dossier n'a pas de version : on se sert de ce qu'il contient"); return; }
        if (address != null && version == null) { source.error(e.value.span, "il manque la version de ce paquet : ${model}"); return; }
        let wanted = if (version != null) parseVersion(version.value.text()!) else null;
        if (version != null && wanted == null) { source.error(version.value.span, "une version s'écrit avec trois nombres, comme \"1.2.0\""); return; }
        let why = if (address != null) whyNotAddress(address.value.text()!) else null;
        if (why != null) { source.error(address!.value.span, why); return; }
        p.needs.push(Need {
            word: e.name, entry: e, address: if (address != null) addressOf(address.value.text()!)! else "",
            path: path?.value?.text() ?? "", version: wanted
        });
    }

    // --- Trouver chaque paquet ---

    // Les paquets d'un paquet que gallop a mis dans packages/ sont à côté de lui.
    method(string) home() {
        if (!fileExists("${folder}.git/gallop")) { return folder; }
        let outer = parentOf(parentOf(folder));
        return if (fileExists(outer + PROJECT_FILE)) outer else folder;
    }

    method(string) storage() { return "${home()}packages/"; }

    method error(p: Package, n: Need, message: string) { p.source!.error(n.entry.span, message); }

    method meet(from: Package, n: Need) {
        n.isMet = true;
        if (n.address == "") { meetFolder(from, n); return; }
        let wanted = n.version!;
        for (let i, p in packages) {
            if (p.address == "" || !isSameRepository(p.address, n.address)) { continue; }
            let known = p.version!;
            if (known.major != wanted.major) {
                error(from, n, "« ${titleOf(from)} » demande la version ${wanted} de ce paquet, et « ${p.askedBy} » la ${known} : un programme "
                    + "n'en contient qu'une, et quand le premier nombre change, l'une ne remplace pas l'autre");
                return;
            }
            n.rank = i;
            if (wanted.isAfter(known)) { // la plus récente des deux convient aux deux
                p.version = wanted;
                p.askedBy = titleOf(from);
                p.needs = [];
                fetch(p, from, n);
            }
            return;
        }
        let lock = lockOf(n.address);
        let p = Package {
            rank: packages.length, folder: "${storage()}${freeName(lock?.folder ?? n.word)}/", address: n.address, askedBy: titleOf(from),
            version: if (lock != null && lock.version.suits(wanted)) lock.version else wanted
        };
        n.rank = packages.length;
        packages.push(p);
        fetch(p, from, n);
    }

    method meetFolder(from: Package, n: Need) {
        if (from.address != "") {
            error(from, n, "« ${from.name} » a besoin d'un dossier qui n'est que sur l'ordinateur de son auteur ; il doit en faire un "
                + "paquet git");
            return;
        }
        let short = shortPath(if (n.path.startsWith("/")) n.path else from.folder + n.path);
        let folder = if (short == "") "" else "${short}/";
        if (short != "" && !folderExists(short)) { error(from, n, "dossier introuvable : « ${n.path} »"); return; }
        for (let i, p in packages) { if (p.folder == folder) { n.rank = i; return; } }
        let p = Package { rank: packages.length, folder: folder, askedBy: titleOf(from), name: n.word };
        n.rank = packages.length;
        packages.push(p);
        let text = readFile(folder + PROJECT_FILE);
        if (text != null) { read(p, Source { path: folder + PROJECT_FILE, text: text, report: report }); }
    }

    // Comment parler de ce paquet, ou du projet, dans un message.
    method(string) titleOf(p: Package) { return if (p.name != "") p.name else p.source!.path; }

    // Le nom de son dossier dans packages/ : deux dépôts peuvent s'appeler pareil.
    method(string) freeName(name: string) {
        var free = name;
        for (var i = 2; packages.any(p => p.folder == "${storage()}${free}/"); i++) { free = "${name}_${i}"; }
        return free;
    }

    // Met dans son dossier la version choisie d'un paquet, puis lit ce dont il a besoin à son tour.
    method fetch(p: Package, from: Package, n: Need) {
        let lock = lockOf(p.address);
        let commit = if (lock != null && lock.version == p.version! && !acceptsMoved) lock.commit else "";
        if (commit != "" && commit == (commitIn(p.folder) ?? "")) { p.commit = commit; }
        else if (!canDownload) { p.isMissing = true; return; }
        else if (!download(p, commit, from, n)) { return; }
        p.name = "";
        let text = readFile(p.folder + PROJECT_FILE);
        if (text != null) { read(p, Source { path: p.folder + PROJECT_FILE, text: text, report: report }); }
        if (p.name == "") { p.name = lastWord(p.address); }
    }

    // `expected` : le commit que retient gallop.lock, ou vide.
    method(bool) download(p: Package, expected: string, from: Package, n: Need) {
        let version = p.version!;
        let title = "${n.word} ${version}";
        let place = p.folder.substring(0, p.folder.length - 1);
        let ready = fetched.find(f => f.version == version && isSameRepository(f.address, p.address));
        let problems: string[] = [];
        let folder = ready?.folder ?? clone(p.address, version, problems);
        if (folder == null) { error(from, n, "impossible de télécharger ${title} : ${problems.join(" ; ")}"); return false; }
        p.commit = commitIn("${folder}/") ?? "";
        if (expected != "" && p.commit != expected) {
            error(from, n, "${title} n'est plus le même : gallop.lock retient le commit ${expected.substring(0, 10)}, et le dépôt donne "
                + "${p.commit.substring(0, 10)} ; si vous faites confiance à ce changement, lancez « gallop update"
                + (if (from == root()) " ${n.word} »" else " »"));
            deleteAll(folder);
            return false;
        }
        if (p.commit == (commitIn(p.folder) ?? "")) { deleteAll(folder); return true; }
        let why = if (folderExists(place)) whyKeep(place) else null;
        if (why != null) { error(from, n, why); deleteAll(folder); return false; }
        if (folderExists(place)) { deleteAll(place); }
        // Un autre gallop a pu faire de même en même temps : « mv » range alors ce dossier dans le sien.
        runProgram("mv", ["--", folder, place]);
        let extra = "${p.folder}${folder.split('/').pop()}";
        if (folderExists(extra)) { deleteAll(extra); }
        if (p.commit != (commitIn(p.folder) ?? "")) {
            error(from, n, "impossible d'écrire dans « ${place} »");
            deleteAll(folder);
            return false;
        }
        eprintln("gallop: ${title} téléchargé");
        return true;
    }

    // Télécharge cette version dans un dossier provisoire, et rien que les fichiers de cette version.
    method(string?) clone(address: string, version: Version, problems: string[]) {
        let storage = storage();
        if (!folderExists(storage) && !createFolder(storage) || !fileExists("${storage}.gitignore") && !writeFile("${storage}.gitignore", "*\n")) {
            problems.push("impossible d'écrire dans « ${storage} »");
            return null;
        }
        let folder = "${storage}.${random(100000000..999999999)}";
        let tag = "refs/tags/${version.tag()}";
        for (let args in [
            ["init", "-q", "--template=", folder],
            ["-C", folder, "fetch", "-q", "--depth", "1", "--no-tags", address, "${tag}:${tag}"],
            ["-C", folder, "-c", "advice.detachedHead=false", "checkout", "-q", "--detach", tag],
        ]) {
            let result = git(args);
            if (result.isOk) { continue; }
            deleteAll(folder);
            let all = versionsOf(address, []) ?? [];
            problems.push(if (all.length == 0 || all.contains(version)) result.problem
                else "ce dépôt n'a pas de version ${version} ; la plus récente est la ${latest(all, null)!}");
            return null;
        }
        writeFile("${folder}/.git/gallop", commitIn("${folder}/") ?? "");
        return folder;
    }

    // Le dossier où cette version vient d'être téléchargée ; le prochain load s'en servira.
    method(string?) fetchEarly(address: string, version: Version, problems: string[]) {
        let folder = clone(address, version, problems);
        if (folder != null) { fetched.push(Fetched { folder: folder, address: address, version: version }); }
        return folder;
    }

    method dropFetched() { for (let f in fetched) { if (folderExists(f.folder)) { deleteAll(f.folder); } } }

    // --- gallop.lock ---

    method(Lock?) lockOf(address: string) {
        return if (forgotten.any(a => isSameRepository(a, address))) null else locks.find(l => isSameRepository(l.address, address));
    }

    method readLocks() {
        let path = home() + LOCK_FILE;
        let text = readFile(path);
        if (text == null) { return; }
        let source = Source { path: path, text: text };
        for (let t in readToml(source)) {
            let texts = ["git", "version", "commit"].map(key => entryNamed(t.entries, key)?.value?.text() ?? "");
            let version = parseVersion(texts[1]);
            if (t.name == "") { continue; }
            if (version == null || !isProjectName(t.name) || !isCommit(texts[2]) || addressOf(texts[0]) == null) {
                source.error(t.span, "ce paquet est mal décrit");
                break;
            }
            locks.push(Lock { folder: t.name, address: texts[0], version: version, commit: texts[2] });
        }
        if (source.report.errors > 0) {
            let first = source.report.messages[0];
            Source { path: path, text: text, report: report }
                .error(first.span, "${first.text} ; ce fichier est écrit par gallop : supprimez-le, et il le refera");
        }
    }

    // Les paquets qui servent vraiment, dans l'ordre où on les rencontre.
    method(Package[]) used() {
        let ranks = [0];
        for (var i = 0; i < ranks.length; i++) {
            for (let n in packages[ranks[i]].needs) {
                let rank = n.rank;
                if (rank != null && !ranks.contains(rank)) { ranks.push(rank); }
            }
        }
        return ranks.map(r => packages[r]);
    }

    // Retient les versions choisies, et retire de packages/ ce qui ne sert plus.
    method settle() {
        if (home() != folder) { return; }
        let kept = used().filter(p => p.address != "");
        let names = kept.map(p => folderName(p));
        names.sort();
        let parts = names.map(name => {
            let p = kept.find(p => folderName(p) == name)!;
            return "[${name}]\ngit = ${quoteToml(p.address)}\nversion = \"${p.version!}\"\ncommit = \"${p.commit}\"\n";
        });
        let path = folder + LOCK_FILE;
        let text = "${LOCK_START}\n\n${parts.join("\n")}";
        if (kept.length == 0) { if (locks.length > 0) { deleteFile(path); } }
        else if ((readFile(path) ?? "") != text && !writeFile(path, text)) { eprintln("gallop: impossible d'écrire « ${path} »"); }
        for (let name in listFolder(storage()) ?? []) {
            let old = storage() + name;
            if (!name.startsWith(".") && !names.contains(name) && folderExists(old) && whyKeep(old) == null) { deleteAll(old); }
        }
    }

    method(string) folderName(p: Package) {
        let parts = p.folder.split('/');
        return parts[parts.length - 2];
    }
}

// Celui d'un fichier seul, qui n'a pas de gallop.toml.
method(Project) plainProject(folder: string, report: Report) {
    let project = Project { folder: folder, report: report };
    project.loadPlain();
    return project;
}

private method(bool) isCommit(text: string) {
    if (text.length < 40) { return false; }
    for (let c in text) { if (!isDigit(c) && (c < 'a' || c > 'f')) { return false; } }
    return true;
}

// Pourquoi ce dossier de packages/ ne peut pas être effacé ; null si gallop l'a téléchargé et que rien n'y a changé.
private method(string?) whyKeep(place: string) {
    let commit = readFile("${place}/.git/gallop");
    if (commit == null) { return "« ${place} » existe déjà et ne vient pas de gallop ; déplacez ce dossier"; }
    let changes = gitIn(place, ["status", "--porcelain"]);
    if (changes.isOk && changes.text == "" && commit == (commitIn("${place}/") ?? "")) { return null; }
    return "« ${place} » contient des modifications, qui seraient perdues ; déplacez ce dossier";
}

// Un dossier de packages/, avec tout ce qu'il contient. « rm » ne suit pas les liens.
private method deleteAll(place: string) { runProgram("rm", ["-rf", "--", place]); }

test "trouve le dossier parent" {
    check(parentOf("") == "../");
    check(parentOf("../") == "../../");
    check(parentOf("a/b/") == "a/");
    check(parentOf("a/") == "");
    check(parentOf("/a/") == "/");
    check(projectAround("/gallop-absent/x.gp") == null);
}

test "refuse les noms qui ne conviennent pas" {
    check(["mon-jeu", "été", "a1", "_x"].all(n => isProjectName(n)));
    check(!["", "1a", "-a", "a b", "a/b", "a.b"].any(n => isProjectName(n)));
    check(wordOf("mon-petit-jeu") == "mon_petit_jeu");
}

private method(string[]) messagesFor(text: string) {
    let report = Report { };
    let project = Project { folder: "/gallop-absent/", report: report, canDownload: false };
    project.load(text);
    return report.messages.map(m => "${m.content.substring(m.span.start, m.span.end())} : ${m.text}");
}

test "vérifie gallop.toml" {
    check(messagesFor("name = \"mon-jeu\"\nversion = \"1.0.0\"\nlicense = \"MIT\"\n[packages]\na = { git = \"exemple.fr/a/b\", version = \"1.0.0\" }") == []);
    check(messagesFor("name = \"mon jeu\"")[0].startsWith("\"mon jeu\" : un nom de projet s'écrit"));
    check(messagesFor("version = 1")[0].startsWith("1 : une version s'écrit avec trois nombres"));
    check(messagesFor("nom = \"a\"")[0].startsWith("nom : « nom » ne sert à rien ici"));
    check(messagesFor("[package]")[0].startsWith("[package] : le titre [package] ne sert à rien ici"));
    let need = (line: string) => messagesFor("[packages]\n${line}")[0];
    check(need("a = \"1.0.0\"").startsWith("\"1.0.0\" : écrivez d'où vient ce paquet : a = { git"));
    check(need("a = { }").startsWith("{ } : écrivez d'où vient ce paquet"));
    check(need("a-b = { path = \"x\" }") == "a-b : « a-b » ne peut pas s'écrire après « import » ; appelez ce paquet a_b");
    check(need("a = { path = \"x\", tag = \"x\" }").startsWith("tag : « tag » est inconnu ici"));
    check(need("a = { path = 1 }") == "1 : texte attendu, entre guillemets");
    check(need("a = { path = \"x\", git = \"https://a.b/c\" }").startsWith("path : un paquet vient d'un dépôt git ou d'un dossier"));
    check(need("a = { path = \"x\", version = \"1.0.0\" }").startsWith("version : un dossier n'a pas de version"));
    check(need("a = { git = \"https://a.b/c\" }").endsWith("il manque la version de ce paquet : a = { git = \"https://...\", version = \"1.2.0\" }"));
    check(need("a = { git = \"https://a.b/c\", version = \"1.0\" }").startsWith("\"1.0\" : une version s'écrit"));
    check(need("a = { git = \"http://a.b/c\", version = \"1.0.0\" }").startsWith("\"http://a.b/c\" : cette adresse n'est pas protégée"));
    check(need("a = { path = \"absent\" }") == "a : dossier introuvable : « absent »");
}
