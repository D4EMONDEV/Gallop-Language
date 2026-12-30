// Les commandes qui s'occupent d'un projet : new, add, remove, update, packages, search, login et publish.
import externs;
import frame;
import git;
import archive;
import project;
import registry;
import source;
import system;
import toml;

// Un message sans endroit précis dans le programme. Renvoie le code de fin de gallop.
method(int) fail(message: string) {
    showProblem("Erreur", message);
    return 1;
}

private let NO_PROJECT = "Il n'y a pas de gallop.toml ici, ni dans les dossiers qui contiennent celui-ci.\nSolution : crée un projet avec « gallop new mon-jeu ».";
private method(string) notVersion(text: string) {
    return "« ${text} » n'est pas une version.\nSolution : écris trois nombres, comme « 1.2.0 ».";
}

// Celui où l'on est, déjà lu ; null après un message.
method(Project?) openHere() {
    let folder = projectAround("") ?? { fail(NO_PROJECT); return null; };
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
    return shortPath(if (isWholePath(path)) path else "${fullPath(".") ?? "."}/${path}");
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
    if (!isProjectName(name)) { return fail("« ${name} » n'est pas un nom de projet.\nSolution : utilise des lettres, des chiffres et « - »."); }
    if (fileExists(path) || folderExists(path)) { return fail("« ${path} » existe déjà.\nSolution : choisis un autre nom."); }
    let isDone = createFolder(path)
        && writeFile("${path}/${PROJECT_FILE}", "name = ${quoteToml(name)}\nversion = \"0.1.0\"\n")
        && writeFile("${path}/main.gp", MAIN)
        && writeFile("${path}/.gitignore", "# Ce que gallop peut refaire.\n/${name}\n/${name}.exe\n/packages/\n");
    if (!isDone) { return fail("Je n'arrive pas à écrire dans « ${path} »."); }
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

    // Son dépôt git, ou « registre:maths » ; null pour un dossier.
    method(string?) addressIn(entry: TomlEntry) {
        return if (entry.value.text() != null) registeredAddress(entry.name) else addressOf(partOf(entry, "git"));
    }

    method(string) versionIn(entry: TomlEntry) { return entry.value.text() ?? partOf(entry, "version"); }

    method(TomlEntry?) from(address: string) { return entries().find(e => isSameRepository(addressIn(e) ?? "", address)); }

    method setVersion(entry: TomlEntry, version: Version) {
        let span = if (entry.value.text() != null) entry.value.span else entryNamed(entry.value.entries()!, "version")?.value?.span ?? return;
        text = replaceIn(text, span, "\"${version}\"");
        tables = readToml(Source { path: PROJECT_FILE, text: text });
    }

    method(bool) close() {
        project.load(text);
        project.dropFetched();
        if (!isAccepted(project.report)) { return false; }
        let path = project.folder + PROJECT_FILE;
        if (writeFile(path, text)) { return true; }
        fail("Je n'arrive pas à écrire « ${path} ».");
        return false;
    }
}

private method(Change?) changeHere() {
    let folder = projectAround("") ?? { fail(NO_PROJECT); return null; };
    let change = Change { project: Project { folder: folder, report: Report { } } };
    return if (change.open()) change else null;
}

method(int) addPackage(place: string, versionText: string?) {
    let change = changeHere() ?? return 1;
    let wanted = if (versionText != null) parseVersion(versionText) else null;
    if (versionText != null && wanted == null) { return fail(notVersion(versionText)); }
    if (isPackageFolder(place)) {
        return if (versionText == null) addFolder(change, place)
            else fail("Un dossier n'a pas de version : on se sert de ce qu'il contient.");
    }
    let problems: string[] = [];
    if (isProjectName(place)) {
        let address = registeredAddress(place);
        let versions = versionsAt(address, problems) ?? return fail(sentence(problems[0]));
        let version = wanted ?? latest(versions, null) ?? {
            return fail("« ${place} » n'est ni un dossier, ni un paquet du registre.\nSolution : cherche le bon nom avec « gallop search », ou donne l'adresse "
                + "du paquet, « gallop add https://exemple.fr/zoe/${place} ».");
        };
        return addFrom(change, address, version);
    }
    let address = addressOf(place);
    let why = whyNotAddress(address ?? place);
    if (address == null || why != null) {
        let isPath = place.startsWith(".") || isWholePath(place) || !place.contains("/");
        return fail(if (isPath) "« ${place} » n'est ni un dossier, ni l'adresse d'un dépôt git." else why ?? "");
    }
    let version = wanted ?? latest(versionsAt(address, problems) ?? [], null);
    if (version == null) {
        return fail(if (problems.length > 0) "Je n'arrive pas à lire ce dépôt : ${problems[0]}."
            else "Ce dépôt n'a pas encore de version.\nSolution : son auteur en publie une avec « gallop publish 1.0.0 ».");
    }
    return addFrom(change, address, version);
}

// Un seul mot peut être le nom d'un paquet du registre : le dossier « csv », plein de tableaux, n'en est pas un.
private method(bool) isPackageFolder(place: string) {
    let files = listFolder(place);
    return files != null && (!isProjectName(place) || files.any(f => f == PROJECT_FILE || f.endsWith(".gp")));
}

// Montre les paquets du registre qui parlent de ce mot, ou tous. Si ce mot est le nom de l'un d'eux, ses versions aussi.
method(int) searchPackages(word: string?) {
    let problems: string[] = [];
    let list = readCatalog(problems) ?? return fail(sentence(problems[0]));
    let found = list.filter(p => p.isAbout(word ?? ""));
    if (list.length == 0) { println("le registre n'a encore aucun paquet"); return 0; }
    if (found.length == 0) { println("aucun paquet ne parle de « ${word ?? ""} » ; « gallop search » les montre tous"); return 0; }
    let width = found.map(p => p.name.length).max()!;
    for (let p in found) { println("${p.name.alignLeft(width)}  ${p.description}"); }
    println("");
    let named = found.find(p => p.name == (word ?? "").toLower().replace("_", "-"));
    if (named == null) { println("pour en ajouter un : gallop add ${found[0].name}"); return 0; }
    let versions = newestFirst(versionsAt(registeredAddress(named.name), problems) ?? return fail(sentence(problems[0])));
    println("versions : ${listed(versions)}\npour l'ajouter : gallop add ${named.name}");
    if (versions.length > 1) { println("pour choisir sa version : gallop add ${named.name} ${versions[1]}"); }
    return 0;
}

// Ajoute ce paquet du registre ou d'un dépôt git, ou passe à cette version s'il est déjà dans gallop.toml.
private method(int) addFrom(change: Change, address: string, version: Version) {
    let project = change.project;
    project.forgotten.push(address);
    let known = change.from(address);
    var word = known?.name ?? "";
    var before = "";
    if (known != null) {
        before = change.versionIn(known);
        change.setVersion(known, version);
    } else {
        let problems: string[] = [];
        let folder = project.fetchEarly(address, version, problems);
        if (folder == null) { return fail("Je n'arrive pas à télécharger ${if (isRegistered(address)) "ce paquet" else "ce dépôt"} : ${problems.join(" ; ")}."); }
        let name = nameIn("${folder}/");
        word = wordOf(if (name != "" && !isRegistered(address)) name else lastWord(address));
        if (isRegistered(address) && entryNamed(change.entries(), word) != null) {
            project.dropFetched();
            return fail("Un autre paquet s'appelle déjà « ${word} ».\nSolution : retire-le d'abord avec « gallop remove ${word} ».");
        }
        let code = addLineFor(change, word, if (isRegistered(address)) "\"${version}\"" else "{ git = ${quoteToml(address)}, version = \"${version}\" }");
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
    if (target == base) { return fail("Un projet ne s'ajoute pas à lui-même."); }
    let isElsewhere = target.split('/')[0] != base.split('/')[0];      // un autre disque de Windows
    let path = if (isWholePath(place) || isElsewhere) target else pathBetween(base, target);
    let given = nameIn("${target}/");
    let word = wordOf(if (given != "") given else target.split('/').pop());
    let old = change.entries().find(e => change.partOf(e, "path") == path);
    if (old != null) { println("${old.name} (${path}) : déjà là"); return 0; }
    let code = addLineFor(change, word, "{ path = ${quoteToml(path)} }");
    if (code != 0) { return code; }
    if (!change.close()) { return 1; }
    println("${word} (${path}) ajouté");
    showOthers(change.project);
    return 0;
}

private method(int) addLineFor(change: Change, word: string, content: string) {
    if (!isProjectName(word)) {
        return fail("« ${word} » ne peut pas s'écrire après « import ».\nSolution : ajoute toi-même ce paquet dans ${PROJECT_FILE}, sous [packages], "
            + "« autre_nom = ${content} ».");
    }
    if (entryNamed(change.entries(), word) != null) {
        return fail("Un autre paquet s'appelle déjà « ${word} ».\nSolution : ajoute toi-même celui-ci dans ${PROJECT_FILE}, sous [packages], "
            + "« autre_nom = ${content} ».");
    }
    change.text = addLine(change.text, change.tables, "packages", "${word} = ${content}");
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
    let change = changeHere() ?? return 1;
    let entry = entryNamed(change.entries(), wordOf(name)) ?? return failUnknown(change, name);
    change.text = removeEntry(change.text, entry);
    if (!change.close()) { return 1; }
    println("${entry.name} retiré");
    return 0;
}

private method(int) failUnknown(change: Change, name: string) {
    let names = change.entries().map(e => e.name);
    return fail("« ${name} » n'est pas dans [packages]" + (if (names.length == 0) ", qui est vide." else ", qui contient : ${names.join(", ")}."));
}

// Passe aux versions les plus récentes qui conviennent. `name` : ce paquet seulement.
method(int) updatePackages(name: string?) {
    let change = changeHere() ?? return 1;
    let project = change.project;
    let word = if (name != null) wordOf(name) else "";
    if (name != null && entryNamed(change.entries(), word) == null) { return failUnknown(change, name); }
    project.acceptsMoved = name == null;
    let lines: string[] = [];
    for (let one in change.entries().map(e => e.name)) {
        if (name != null && one != word) { continue; }
        let entry = entryNamed(change.entries(), one)!;
        let address = change.addressIn(entry);
        let current = parseVersion(change.versionIn(entry));
        if (address == null || current == null) {
            if (name != null) { return fail("« ${one} » est un dossier de cet ordinateur : on se sert toujours de ce qu'il contient."); }
            continue;
        }
        let problems: string[] = [];
        let versions = versionsAt(address, problems) ?? return fail("Je n'arrive pas à chercher les versions de « ${one} » : ${problems[0]}.");
        project.forgotten.push(address);
        let best = latest(versions, current) ?? current;
        change.setVersion(entry, best);
        lines.push(if (best == current) "${one} ${current} : déjà à jour" else "${one} ${current} → ${best}");
        let newest = latest(versions, null);
        if (newest != null && newest.major > best.major) {
            lines.push("  une version ${newest} existe, qui peut demander de changer ton programme ; pour l'essayer : "
                + "gallop add ${if (isRegistered(address)) one else address} ${newest}");
        }
    }
    if (!change.close()) { return 1; }
    println(if (lines.length > 0) lines.join("\n") else "aucun paquet à mettre à jour");
    return 0;
}

// --- gallop packages ----------------------------------------------------------------

// Télécharge ce qui manque, et montre la liste.
method(int) listPackages() {
    let project = openHere() ?? return 1;
    let list = project.used().filter(p => p.rank > 0);
    if (list.length == 0) { println("aucun paquet ; « gallop search » en montre, et « gallop add » les ajoute"); return 0; }
    let words = list.map(p => project.root().needs.find(n => n.rank! == p.rank)?.word);     // null : demandé par un autre paquet
    let titles: string[] = [];
    for (let i, p in list) { titles.push((words[i] ?? p.name) + (if (p.address != "") " ${p.version!}" else "")); }
    let width = titles.map(t => t.length).max()!;
    for (let i, p in list) {
        println("${titles[i].alignLeft(width)}  ${if (p.address != "") pageOf(p.address) else p.folder}${if (words[i] != null) "" else "  (pour ${p.askedBy})"}");
    }
    return 0;
}

// --- gallop login et publish --------------------------------------------------------

// Demande une clé, et la garde pour « gallop publish » si le registre la connaît.
method(int) login() {
    println("La clé que t'a donnée la personne qui s'occupe de ${registryPlace()} (elle ne s'affiche pas) :");
    showTyping(false);
    let key = (readLine() ?? "").trim();
    showTyping(true);
    if (key == "") { return fail("Tu n'as donné aucune clé."); }
    let problems: string[] = [];
    let owner = ownerOf(key, problems) ?? return fail(sentence(problems[0]));
    if (!keepKey(key)) { return fail("Je n'arrive pas à écrire « ${keyFile()} »."); }
    println("Bonjour, ${owner} ; « gallop publish » enverra maintenant tes paquets au registre.\nCette clé est rangée dans ${keyFile()}, que toi seul lis.");
    return 0;
}

// Ce projet va-t-il aussi dans le registre ? Il faut une clé, et un paquet que l'on puisse importer : un programme n'a que son étiquette git.
private method(bool) isForRegistry(project: Project) {
    return knownKey() != "" && fileExists(project.folder + project.root().entryFile()) && project.root().needs.all(n => isRegistered(n.address));
}

// Le registre acceptera-t-il cette version ? Mieux vaut le savoir avant de poser une étiquette. null si oui, sinon le code de fin de gallop.
private method(int?) askRegistry(project: Project, version: Version) {
    let name = project.root().name;
    let why = whyNotPackageName(name);
    if (why != null) { return fail("${capital(why)}.\nSolution : change « name » dans ${PROJECT_FILE}."); }
    let problems: string[] = [];
    if (ownerOf(knownKey(), problems) == null) { return fail(sentence(problems[0])); }
    let known = publishedVersions(name, problems) ?? return fail(sentence(problems[0]));
    if (known.contains("${version}")) { return fail("La version ${version} de « ${name} » est déjà dans le registre, et n'y changera plus.\nSolution : publie la suivante."); }
    if (known.length > 0 || getEnv("GALLOP_KEY") != null) { return null; }
    let answer = readLine("« ${name} » n'est pas encore dans le registre. Tout le monde pourra lire ses fichiers, et cette version y restera. Le publier ? (oui ou non) ") ?? "";
    return if (answer.trim().toLower() is "oui" or "o") null else fail("Rien n'a été publié.");
}

private method(int) sendTo(project: Project, version: Version, bytes: int[]) {
    let problems: string[] = [];
    let title = "${project.root().name} ${version}";
    if (send(bytes, knownKey(), problems)) {
        println("${title} est dans le registre : ${pageOf(registeredAddress(project.root().name))}");
        return 0;
    }
    return fail("${title} n'est pas dans le registre : ${problems[0]}.\nSolution : pour réessayer, lance « gallop publish ${version} ».");
}

// `runTests` : renvoie 0 si tout va bien.
method(int) publish(versionText: string, runTests: () => int) {
    let version = parseVersion(versionText) ?? return fail(notVersion(versionText));
    let project = openHere() ?? return 1;
    let folder = project.folder;
    let isShared = isForRegistry(project);
    let problems: string[] = [];
    let local = project.root().needs.find(n => n.address == "");
    if (local != null) {
        return fail("« ${local.word} » est un dossier de cet ordinateur, que les autres n'auront pas.\nSolution : fais-en d'abord un paquet du registre, ou un dépôt git.");
    }
    if (!folderExists("${folder}.git") && !fileExists("${folder}.git")) {
        return fail("Ce projet n'est pas un dépôt git.\nSolution : crée-le avec « git init », puis « git add . » et « git commit ».");
    }
    let known = versionsIn(folder);
    if (isShared && known.contains(version)) {          // une version d'avant, ou dont l'envoi avait échoué
        let bytes = pack(folder, version.tag(), version, problems) ?? return fail("La version ${version} de git ne convient pas au registre : ${problems[0]}.");
        return askRegistry(project, version) ?? sendTo(project, version, bytes);
    }
    let changes = gitIn(folder, ["status", "--porcelain"]);
    if (!changes.isOk) { return fail("${changes.problem}."); }
    if (changes.text != "") {
        let lines = changes.text.split('\n').filter(l => l != "");
        return fail("Ces fichiers ont changé depuis le dernier commit :\n"
            + lines.slice(0, min(lines.length, 10)).map(l => "  ${l}").join("\n") + (if (lines.length > 10) "\n  ..." else "")
            + "\nSolution : garde-les d'abord avec « git add » et « git commit ».");
    }
    if (known.contains(version)) { return fail("La version ${version} existe déjà ; la plus récente est la ${latest(known, null)!}."); }
    let refused = if (isShared) askRegistry(project, version) else null;
    if (refused != null) { return refused; }
    if (runTests() != 0) { return fail("Rien n'a été publié.\nPourquoi : il reste une erreur, ou un test qui échoue."); }

    let path = folder + PROJECT_FILE;
    let before = readFile(path) ?? "";
    let text = withVersion(before, version);
    if (text != before) {
        let isDone = writeFile(path, text);
        let commit = gitIn(folder, ["commit", "-q", "-m", "Version ${version}", "--", PROJECT_FILE]);
        if (!isDone || !commit.isOk) {
            writeFile(path, before);
            return fail("Je n'arrive pas à enregistrer la version dans git : ${commit.problem}.");
        }
    }
    let bytes = if (isShared) pack(folder, "HEAD", version, problems) else null;
    if (isShared && bytes == null) { return fail("Rien n'a été publié : ${problems[0]}."); }
    let tag = gitIn(folder, ["tag", "-a", version.tag(), "-m", "Version ${version}"]);
    if (!tag.isOk) { return fail("Je n'arrive pas à poser l'étiquette ${version.tag()} : ${tag.problem}."); }
    let code = if (bytes != null) sendTo(project, version, bytes) else 0;
    showPush(folder, "${nameOf(project)} ${version}", version.tag(), bytes != null);
    if (knownKey() == "") { return code; }
    let entry = project.root().entryFile();
    let other = project.root().needs.find(n => !isRegistered(n.address));
    if (!fileExists(folder + entry)) {
        if (fileExists("${folder}main.gp")) { return code; }          // un programme n'a pas à s'importer
        println("  il n'est pas envoyé au registre, car il lui manque « ${entry} », le fichier que donne « import ${wordOf(project.root().name)}; »");
    } else if (other != null) {
        println("  il n'est pas envoyé au registre, car « ${other.word} », dont il a besoin, n'en vient pas");
    }
    return code;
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

private method showPush(folder: string, title: string, tag: string, isForRegistry: bool) {
    let remote = gitIn(folder, ["remote"]).text.split('\n')[0].trim();
    if (isForRegistry && remote == "") { return; }         // le registre suffit
    let branch = gitIn(folder, ["branch", "--show-current"]).text.trim();
    println(if (isForRegistry) "pour envoyer aussi ${title} à ton dépôt git :" else "${title} est prêt, sur cet ordinateur ; pour l'envoyer en ligne :");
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
