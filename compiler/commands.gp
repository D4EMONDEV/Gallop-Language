// Les commandes qui s'occupent d'un projet : new, add, remove, update, packages, search et publish.
import catalog;
import externs;
import git;
import project;
import source;
import toml;

// Un message sans endroit précis dans le programme. Renvoie le code de fin de gallop.
method(int) fail(message: string) {
    eprintln("gallop: ${message}");
    return 1;
}

private let NO_PROJECT = "aucun gallop.toml ici, ni dans les dossiers qui contiennent celui-ci ; « gallop new mon-jeu » crée un projet";
private let NOT_VERSION = "une version s'écrit avec trois nombres, comme 1.2.0";

// Celui où l'on est, déjà lu ; null après un message.
method(Project?) openHere() {
    let folder = projectAround("");
    if (folder == null) { fail(NO_PROJECT); return null; }
    let project = Project { folder: folder, report: Report { } };
    project.load();
    return if (isAccepted(project.report)) project else null;
}

// Affiche les messages ; false s'il y a des erreurs.
method(bool) isAccepted(report: Report) {
    if (report.print() && report.errors == 0) { return true; }
    report.printCount();
    return false;
}

// Le nom de ce projet, ou à défaut celui de son dossier.
method(string) nameOf(project: Project) {
    let name = project.root().name;
    return if (name != "") name else absolute(project.folder).split('/').pop();
}

private method(string) absolute(path: string) {
    return shortPath(if (path.startsWith("/")) path else "${capture("pwd", ["-P"]).text.trim()}/${path}");
}

// Le chemin qui mène d'un dossier à l'autre : ../outils.
private method(string) pathBetween(from: string, to: string) {
    let a = from.split('/');
    let b = to.split('/');
    var same = 0;
    while (same < a.length && same < b.length && a[same] == b[same]) { same++; }
    let parts: string[] = [];
    for (let i in same..<a.length) { parts.push(".."); }
    for (let i in same..<b.length) { parts.push(b[i]); }
    return parts.join("/");
}

// --- gallop new ---------------------------------------------------------------------

private let MAIN = """
    // « gallop run » lance ce programme, et « gallop test » ses tests.
    method main() {
        println(salut("tout le monde"));
    }

    method(string) salut(nom: string) {
        return "Bonjour, \${nom} !";
    }

    test "salue par son nom" {
        check(salut("Zoé") == "Bonjour, Zoé !");
    }

    """;

method(int) createProject(place: string) {
    let path = if (place.endsWith("/")) place.substring(0, place.length - 1) else place;
    let name = path.split('/').pop();
    if (!isProjectName(name)) { return fail("« ${name} » ne convient pas : un nom de projet s'écrit avec des lettres, des chiffres et « - »"); }
    if (fileExists(path) || folderExists(path)) { return fail("« ${path} » existe déjà"); }
    let isDone = createFolder(path)
        && writeFile("${path}/${PROJECT_FILE}", "name = ${quoteToml(name)}\nversion = \"0.1.0\"\n")
        && writeFile("${path}/main.gp", MAIN)
        && writeFile("${path}/.gitignore", "# Ce que gallop peut refaire.\n/${name}\n/packages/\n");
    if (!isDone) { return fail("impossible d'écrire dans « ${path} »"); }
    println("${name} créé ; pour le lancer :\n  cd ${path}\n  gallop run");
    return 0;
}

// --- gallop add, remove et update ---------------------------------------------------

// Un changement de gallop.toml, qui n'est écrit que si tous les paquets se trouvent.
private class Change {
    let project: Project;
    var text: string = "";          // celui de gallop.toml
    var tables: TomlTable[] = [];

    method(bool) open() {
        let path = project.folder + PROJECT_FILE;
        text = readFile(path) ?? "";
        let source = Source { path: path, text: text };
        tables = readToml(source);
        return isAccepted(source.report);
    }

    method(TomlEntry[]) entries() { return tables.find(t => t.name == "packages")?.entries ?? []; }

    // Ce qui suit « git », ou « path », sur la ligne de ce paquet.
    method(string) partOf(entry: TomlEntry, name: string) {
        return entryNamed(entry.value.entries() ?? [], name)?.value?.text() ?? "";
    }

    method(TomlEntry?) from(address: string) {
        return entries().find(e => partOf(e, "git") != "" && isSameRepository(addressOf(partOf(e, "git")) ?? "", address));
    }

    method setVersion(entry: TomlEntry, version: Version) {
        let old = entryNamed(entry.value.entries()!, "version");
        if (old == null) { return; }
        text = replaceIn(text, old.value.span, "\"${version}\"");
        tables = readToml(Source { path: PROJECT_FILE, text: text });
    }

    method(bool) close() {
        project.load(text);
        project.dropFetched();
        if (!isAccepted(project.report)) { return false; }
        let path = project.folder + PROJECT_FILE;
        if (writeFile(path, text)) { return true; }
        fail("impossible d'écrire « ${path} »");
        return false;
    }
}

private method(Change?) changeHere() {
    let folder = projectAround("");
    if (folder == null) { fail(NO_PROJECT); return null; }
    let change = Change { project: Project { folder: folder, report: Report { } } };
    return if (change.open()) change else null;
}

method(int) addPackage(place: string, versionText: string?) {
    let change = changeHere();
    if (change == null) { return 1; }
    let wanted = if (versionText != null) parseVersion(versionText) else null;
    if (versionText != null && wanted == null) { return fail("« ${versionText} » ne convient pas : ${NOT_VERSION}"); }
    if (isPackageFolder(place)) {
        return if (versionText == null) addFolder(change, place)
            else fail("un dossier n'a pas de version : on se sert de ce qu'il contient");
    }
    let listed = if (isProjectName(place)) find(place) else null;
    if (isProjectName(place) && listed == null) { return 1; }
    let address = listed?.address ?? addressOf(place);
    let why = whyNotAddress(address ?? place);
    if (address == null || why != null) {
        let isPath = place.startsWith(".") || place.startsWith("/") || !place.contains("/");
        return fail(if (isPath) "« ${place} » n'est ni un dossier, ni l'adresse d'un dépôt git" else "« ${place} » : ${why ?? ""}");
    }
    let problems: string[] = [];
    let version = wanted ?? latest(versionsOf(address, problems) ?? [], null);
    if (version == null) {
        return fail(if (problems.length > 0) "impossible de lire ce dépôt : ${problems[0]}"
            else "ce dépôt n'a pas encore de version ; son auteur en publie une avec « gallop publish 1.0.0 »");
    }
    return addRepository(change, address, version, if (listed != null) wordOf(listed.name) else "");
}

// Un seul mot peut être le nom d'un paquet de la liste : le dossier « csv », plein de tableaux, n'en est pas un.
private method(bool) isPackageFolder(place: string) {
    let files = listFolder(place);
    return files != null && (!isProjectName(place) || files.any(f => f == PROJECT_FILE || f.endsWith(".gp")));
}

// Ce paquet de la liste ; null après un message.
private method(Listed?) find(name: string) {
    let problems: string[] = [];
    let list = readCatalog(problems);
    if (list == null) { fail("impossible de lire la liste des paquets : ${problems[0]}"); return null; }
    let found = list.find(p => wordOf(p.name) == wordOf(name));
    if (found == null) {
        fail("« ${name} » n'est ni un dossier, ni un paquet de la liste, que montre « gallop search » ; les autres s'ajoutent par leur "
            + "adresse : gallop add https://exemple.fr/zoe/${name}");
    }
    return found;
}

// Montre les paquets de la liste qui parlent de ce mot, ou tous.
method(int) searchPackages(word: string?) {
    let problems: string[] = [];
    let list = readCatalog(problems);
    if (list == null) { return fail("impossible de lire la liste des paquets : ${problems[0]}"); }
    let found = list.filter(p => p.isAbout(word ?? ""));
    if (found.length == 0) { println("aucun paquet ne parle de « ${word ?? ""} » ; « gallop search » les montre tous"); return 0; }
    let width = found.map(p => p.name.length).max()!;
    for (let p in found) { println("${p.name.alignLeft(width)}  ${p.description}"); }
    println("\npour en ajouter un : gallop add ${found[0].name}");
    return 0;
}

// `listedAs` : son nom dans la liste des paquets, ou vide.
private method(int) addRepository(change: Change, address: string, version: Version, listedAs: string) {
    let project = change.project;
    project.forgotten.push(address);
    let known = change.from(address);
    var word = known?.name ?? "";
    var before = "";
    if (known != null) {
        before = change.partOf(known, "version");
        change.setVersion(known, version);
    } else {
        let problems: string[] = [];
        let folder = project.fetchEarly(address, version, problems);
        if (folder == null) { return fail("impossible de télécharger ce dépôt : ${problems.join(" ; ")}"); }
        let name = nameIn("${folder}/");
        word = if (listedAs != "") listedAs else wordOf(if (name != "") name else lastWord(address));
        let code = addLineFor(change, word, "git = ${quoteToml(address)}, version = \"${version}\"");
        if (code != 0) { project.dropFetched(); return code; }
    }
    if (!change.close()) { return 1; }
    println(if (before == "") "${word} ${version} ajouté" else if (before == "${version}") "${word} ${version} : déjà là"
        else "${word} ${before} → ${version}");
    let p = project.packages[project.root().need(word)!.rank!];
    if (p.version! != version) { println("  un autre paquet demande la ${p.version!} : c'est elle qui servira"); }
    showOthers(project);
    return 0;
}

private method(int) addFolder(change: Change, place: string) {
    let target = absolute(place);
    let base = absolute(change.project.folder);
    if (target == base) { return fail("un projet ne s'ajoute pas à lui-même"); }
    let path = if (place.startsWith("/")) target else pathBetween(base, target);
    let given = nameIn("${target}/");
    let word = wordOf(if (given != "") given else target.split('/').pop());
    let old = change.entries().find(e => change.partOf(e, "path") == path);
    if (old != null) { println("${old.name} (${path}) : déjà là"); return 0; }
    let code = addLineFor(change, word, "path = ${quoteToml(path)}");
    if (code != 0) { return code; }
    if (!change.close()) { return 1; }
    println("${word} (${path}) ajouté");
    showOthers(change.project);
    return 0;
}

private method(int) addLineFor(change: Change, word: string, content: string) {
    if (!isProjectName(word)) {
        return fail("« ${word} » ne peut pas s'écrire après « import » ; ajoutez vous-même ce paquet dans ${PROJECT_FILE}, sous [packages] : "
            + "autre_nom = { ${content} }");
    }
    if (entryNamed(change.entries(), word) != null) {
        return fail("un autre paquet s'appelle déjà « ${word} » ; ajoutez vous-même celui-ci dans ${PROJECT_FILE}, sous [packages] : "
            + "autre_nom = { ${content} }");
    }
    change.text = addLine(change.text, change.tables, "packages", "${word} = { ${content} }");
    return 0;
}

// Le nom que se donne le paquet de ce dossier, ou vide.
private method(string) nameIn(folder: string) {
    let path = folder + PROJECT_FILE;
    let tables = readToml(Source { path: path, text: readFile(path) ?? "" });
    let name = entryNamed(tables[0].entries, "name")?.value?.text() ?? "";
    return if (isProjectName(name)) name else "";
}

// Les paquets que d'autres ont demandés, et qui n'étaient pas là avant, ou dans une autre version.
private method showOthers(project: Project) {
    for (let p in project.used()) {
        let isOld = p.address == "" || project.locks.any(l => isSameRepository(l.address, p.address) && l.version == p.version!);
        if (!isOld && !project.root().needs.any(n => n.rank! == p.rank)) {
            println("  avec ${p.name} ${p.version!}, dont ${p.askedBy} a besoin");
        }
    }
}

method(int) removePackage(name: string) {
    let change = changeHere();
    if (change == null) { return 1; }
    let entry = entryNamed(change.entries(), wordOf(name));
    if (entry == null) { return failUnknown(change, name); }
    change.text = removeEntry(change.text, entry);
    if (!change.close()) { return 1; }
    println("${entry.name} retiré");
    return 0;
}

private method(int) failUnknown(change: Change, name: string) {
    let names = change.entries().map(e => e.name);
    return fail("« ${name} » n'est pas dans [packages]" + (if (names.length == 0) ", qui est vide" else ", qui contient : ${names.join(", ")}"));
}

// Passe aux versions les plus récentes qui conviennent. `name` : ce paquet seulement.
method(int) updatePackages(name: string?) {
    let change = changeHere();
    if (change == null) { return 1; }
    let project = change.project;
    let word = if (name != null) wordOf(name) else "";
    if (name != null && entryNamed(change.entries(), word) == null) { return failUnknown(change, name); }
    project.acceptsMoved = name == null;
    let lines: string[] = [];
    for (let one in change.entries().map(e => e.name)) {
        if (name != null && one != word) { continue; }
        let entry = entryNamed(change.entries(), one)!;
        let address = addressOf(change.partOf(entry, "git"));
        let current = parseVersion(change.partOf(entry, "version"));
        if (address == null || current == null) {
            if (name != null) { return fail("« ${one} » est un dossier de cet ordinateur : on se sert toujours de ce qu'il contient"); }
            continue;
        }
        let problems: string[] = [];
        let versions = versionsOf(address, problems);
        if (versions == null) { return fail("impossible de lire le dépôt de « ${one} » : ${problems[0]}"); }
        project.forgotten.push(address);
        let best = latest(versions, current) ?? current;
        change.setVersion(entry, best);
        lines.push(if (best == current) "${one} ${current} : déjà à jour" else "${one} ${current} → ${best}");
        let newest = latest(versions, null);
        if (newest != null && newest.major > best.major) {
            lines.push("  une version ${newest} existe, qui peut demander de changer votre programme ; pour l'essayer : "
                + "gallop add ${address} ${newest}");
        }
    }
    if (!change.close()) { return 1; }
    println(if (lines.length > 0) lines.join("\n") else "aucun paquet à mettre à jour");
    return 0;
}

// --- gallop packages ----------------------------------------------------------------

// Télécharge ce qui manque, et montre la liste.
method(int) listPackages() {
    let project = openHere();
    if (project == null) { return 1; }
    let list = project.used().filter(p => p.rank > 0);
    if (list.length == 0) { println("aucun paquet ; « gallop search » en montre, et « gallop add » les ajoute"); return 0; }
    let words = list.map(p => project.root().needs.find(n => n.rank! == p.rank)?.word);     // null : demandé par un autre paquet
    let titles: string[] = [];
    for (let i, p in list) { titles.push((words[i] ?? p.name) + (if (p.address != "") " ${p.version!}" else "")); }
    let width = titles.map(t => t.length).max()!;
    for (let i, p in list) {
        println("${titles[i].alignLeft(width)}  ${if (p.address != "") p.address else p.folder}${if (words[i] != null) "" else "  (pour ${p.askedBy})"}");
    }
    return 0;
}

// --- gallop publish -----------------------------------------------------------------

// `runTests` : renvoie 0 si tout va bien.
method(int) publish(versionText: string, runTests: () => int) {
    let version = parseVersion(versionText);
    if (version == null) { return fail("« ${versionText} » ne convient pas : ${NOT_VERSION}"); }
    let project = openHere();
    if (project == null) { return 1; }
    let folder = project.folder;
    let local = project.root().needs.find(n => n.address == "");
    if (local != null) {
        return fail("« ${local.word} » est un dossier de cet ordinateur, que les autres n'auront pas ; faites-en d'abord un paquet git");
    }
    if (!folderExists("${folder}.git") && !fileExists("${folder}.git")) {
        return fail("ce projet n'est pas un dépôt git ; créez-le avec « git init », puis « git add . » et « git commit »");
    }
    let changes = gitIn(folder, ["status", "--porcelain"]);
    if (!changes.isOk) { return fail(changes.problem); }
    if (changes.text != "") {
        let lines = changes.text.split('\n').filter(l => l != "");
        return fail("ces fichiers ont changé depuis le dernier commit ; gardez-les d'abord avec « git add » et « git commit » :\n"
            + lines.slice(0, min(lines.length, 10)).map(l => "  ${l}").join("\n") + (if (lines.length > 10) "\n  ..." else ""));
    }
    let known = versionsIn(folder);
    if (known.contains(version)) { return fail("la version ${version} existe déjà ; la plus récente est la ${latest(known, null)!}"); }
    if (runTests() != 0) { return fail("rien n'a été publié"); }

    let path = folder + PROJECT_FILE;
    let before = readFile(path) ?? "";
    let text = withVersion(before, version);
    if (text != before) {
        let isDone = writeFile(path, text);
        let commit = gitIn(folder, ["commit", "-q", "-m", "Version ${version}", "--", PROJECT_FILE]);
        if (!isDone || !commit.isOk) {
            writeFile(path, before);
            return fail("impossible d'enregistrer la version dans git : ${commit.problem}");
        }
    }
    let tag = gitIn(folder, ["tag", "-a", version.tag(), "-m", "Version ${version}"]);
    if (!tag.isOk) { return fail("impossible de poser l'étiquette ${version.tag()} : ${tag.problem}"); }
    showPush(folder, "${nameOf(project)} ${version}", version.tag());
    return 0;
}

private method(Version[]) versionsIn(folder: string) {
    let versions: Version[] = [];
    for (let line in gitIn(folder, ["tag", "--list", "v*"]).text.split('\n')) {
        let version = if (line.startsWith("v")) parseVersion(line.trim().substring(1)) else null;
        if (version != null) { versions.push(version); }
    }
    return versions;
}

// Le texte de gallop.toml, avec cette version.
private method(string) withVersion(text: string, version: Version) {
    let tables = readToml(Source { path: PROJECT_FILE, text: text });
    let entry = entryNamed(tables[0].entries, "version");
    return if (entry != null) replaceIn(text, entry.value.span, "\"${version}\"") else addFirst(text, tables, "version = \"${version}\"");
}

private method showPush(folder: string, title: string, tag: string) {
    let remote = gitIn(folder, ["remote"]).text.split('\n')[0].trim();
    let branch = gitIn(folder, ["branch", "--show-current"]).text.trim();
    println("${title} est prêt, sur cet ordinateur ; pour l'envoyer en ligne :");
    if (remote == "") { println("  git remote add origin ADRESSE"); }
    println("  git push ${if (remote == "") "origin" else remote} ${if (branch == "") "HEAD" else branch} ${tag}");
}

test "trouve le chemin entre deux dossiers" {
    check(pathBetween("/a/jeu", "/a/outils") == "../outils");
    check(pathBetween("/a/jeu", "/a/jeu/sous/outils") == "sous/outils");
    check(pathBetween("/a/b/jeu", "/c") == "../../../c");
}

test "écrit la version dans gallop.toml" {
    let version = Version { major: 1, minor: 2, patch: 0 };
    check(withVersion("name = \"a\"\nversion = '0.1.0' # ici\n", version) == "name = \"a\"\nversion = \"1.2.0\" # ici\n");
    check(withVersion("name = \"a\"\n\n[packages]\n", version) == "name = \"a\"\nversion = \"1.2.0\"\n\n[packages]\n");
}
