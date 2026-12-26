// Les fichiers .gp qu'un éditeur peut avoir à connaître : ceux des dossiers ouverts, et ceux du programme de chaque fichier.
import analysis;
import lexer;
import modules;
import outline;
import parser;
import project;
import source;

private let MAX_FOLDERS = 5000;     // au-delà, on n'a pas ouvert le dossier d'un programme, mais tout un disque
private let MAX_LEVELS = 40;

// Ce qu'on a retenu d'un fichier : à refaire si son texte a changé.
class KnownFile {
    let path: string;
    let text: string;
    let imports: string[];
    private var items: Item[]? = null;

    // Ce qu'il déclare. Même mal écrit, il en reste souvent quelque chose.
    method(Item[]) outline() {
        let known = items;
        if (known != null) { return known; }
        let source = Source { path: path, text: text };
        let tokens = Lexer(source).run();
        let list = outlineOf(text, tokens, Parser { source: source, tokens: tokens }.run());
        items = list;
        return list;
    }
}

class Workspace {
    let openFiles: string[string] = [];     // les textes que l'éditeur est en train de modifier, par leur chemin
    var folders: string[] = [];             // les dossiers qu'il montre, avec leur « / » final
    var isCut: bool = false;                // ils en contiennent trop d'autres pour tout lire
    private let known: KnownFile[string] = [];
    private var visited: int = 0;

    method(KnownFile?) file(path: string) {
        let text = openFiles[path] ?? readFile(path);
        if (text == null) { return null; }
        let before = known[path];
        if (before != null && before.text == text) { return before; }
        let tokens = if (text.contains("import")) Lexer(Source { path: path, text: text }).run() else [];
        let file = KnownFile { path: path, text: text, imports: importsOf(tokens) };
        known[path] = file;
        return file;
    }

    // Les fichiers des dossiers ouverts, et ceux du dossier d'où part le programme de celui-ci.
    method(string[]) filesAround(path: string) {
        let found: bool[string] = [];
        if (path.endsWith(".gp")) { found[path] = true; }
        visited = 0;
        isCut = false;
        for (let folder in folders) { addFiles(folder, found, 0, true); }
        if (path.startsWith("/")) { addFiles(homeOf(path), found, 0, true); }
        for (let other, text in openFiles) { if (other.startsWith("/")) { found[other] = true; } }
        return found.keys();
    }

    // Ceux de ce dossier et des siens, sauf les projets qu'il contient.
    method(string[]) filesIn(folder: string) {
        let found: bool[string] = [];
        visited = 0;
        if (folder.startsWith("/")) { addFiles(folder, found, 0, false); }
        for (let other, text in openFiles) { if (folder != "" && other.startsWith(folder) && other.endsWith(".gp")) { found[other] = true; } }
        return found.keys();
    }

    private method addFiles(folder: string, found: bool[string], depth: int, isWhole: bool) {
        visited++;
        if (visited > MAX_FOLDERS || depth > MAX_LEVELS) { isCut = true; return; }
        for (let name in listFolder(folder) ?? []) {
            let path = folder + name;
            if (name.startsWith(".") || found.contains(path)) { continue; }
            if (name.endsWith(".gp") && fileExists(path)) { found[path] = true; }
            else if (folderExists(path) && (isWhole || !fileExists("${path}/${PROJECT_FILE}"))) { addFiles("${path}/", found, depth + 1, isWhole); }
        }
    }

    // Le dossier d'où partent les imports de ce fichier : celui de son projet, s'il en a un.
    method(string) homeOf(path: string) {
        return projectAround(path) ?? rootOf(path, file(path)?.imports ?? [], openFiles);
    }

    // Le dossier d'où partent les imports d'un fichier sans projet. Si les siens ne le disent pas, c'est celui du programme qui
    // l'importe.
    method(string) rootFor(path: string, imports: string[]) {
        let own = rootOf(path, imports, openFiles);
        let isKnown = (root: string, name: string) => openFiles.contains(root + fileOf(name)) || fileExists(root + fileOf(name));
        if (own != folderOf(path) || imports.length > 0 && imports.all(name => isKnown(own, name))) { return own; }
        let word = path.split('/').pop();
        for (let other in filesAround(path)) {
            let names = file(other)?.imports ?? [];
            if (!names.any(name => fileOf(name).split('/').pop() == word)) { continue; }
            let root = rootOf(other, names, openFiles);
            if (names.any(name => root + fileOf(name) == path)) { return root; }
        }
        return own;
    }

    // Des programmes qui, à eux tous, contiennent chaque fichier où l'un de ces mots peut désigner ce que déclarent les fichiers
    // `declared`. `from` : celui où l'on se trouve. `done` : ceux que l'on a déjà analysés, par leur fichier principal.
    method(Analysis[]) programsUsing(declared: string[], from: string, words: string[], done: Analysis[string]) {
        let links = Links { workspace: this };
        for (let path in filesAround(from)) { links.add(path); }
        for (let path in declared) { links.add(path); }
        let users = links.usersOf(declared);
        let left: bool[string] = [];
        for (let path in declared) { left[path] = true; }
        for (let path in users) {
            let text = file(path)?.text ?? "";
            if (words.any(w => text.contains(w))) { left[path] = true; }
        }
        // D'abord ceux que personne n'importe : chacun en contient beaucoup d'autres.
        let imported: bool[string] = [];
        for (let path in users) { for (let other in links.targets[path] ?? []) { if (other != path) { imported[other] = true; } } }
        let order = users.filter(path => !imported.contains(path));
        for (let path in users) { if (left.contains(path)) { order.push(path); } }
        let programs: Analysis[] = [];
        for (let path in order) {
            if (!links.reachedFrom(path).any(p => left.contains(p))) { continue; }
            let a = done[path] ?? analyseProgram(path, file(path)?.text ?? "", openFiles);
            done[path] = a;
            programs.push(a);
            for (let m in a.program.modules) { left.remove(m.source.path); }
        }
        return programs;
    }
}

// Quel fichier importe quels autres.
private class Links {
    let workspace: Workspace;
    let targets: string[][string] = [];
    private let homes: string[string] = [];         // le projet de chaque dossier ; vide s'il n'en a pas
    private let projects: Project[string] = [];

    method add(path: string) {
        let waiting = [path];
        while (waiting.length > 0) {
            let next = waiting.pop();
            if (targets.contains(next)) { continue; }
            let file = workspace.file(next);
            if (file == null) { continue; }
            let list = targetsOf(file);
            targets[next] = list;
            waiting.pushAll(list);
        }
    }

    private method(string[]) targetsOf(file: KnownFile) {
        if (file.imports.length == 0) { return []; }
        let folder = folderOf(file.path);
        if (!homes.contains(folder)) { homes[folder] = projectAround(file.path) ?? ""; }
        let home = homes.get(folder, "");
        if (home == "") {
            let root = rootOf(file.path, file.imports, workspace.openFiles);
            return file.imports.map(name => root + fileOf(name));
        }
        if (!projects.contains(home)) {
            let project = Project { folder: home, report: Report { }, canDownload: false };
            project.load();
            projects[home] = project;
        }
        let project = projects[home]!;
        return file.imports.map(name => project.pathOf(name));
    }

    // Ces fichiers, et tous ceux qui les importent, directement ou non.
    method(string[]) usersOf(paths: string[]) {
        let users: string[][string] = [];
        for (let from, list in targets) {
            for (let to in list) {
                let others = users[to];
                if (others != null) { others.push(from); } else { users[to] = [from]; }
            }
        }
        return spread(paths, users);
    }

    method(string[]) reachedFrom(path: string) { return spread([path], targets); }

    private method(string[]) spread(paths: string[], links: string[][string]) {
        let found: bool[string] = [];
        let list = paths.copy();
        for (let path in list) { found[path] = true; }
        for (var i = 0; i < list.length; i++) {
            for (let next in links[list[i]] ?? []) {
                if (found.contains(next)) { continue; }
                found[next] = true;
                list.push(next);
            }
        }
        return list;
    }
}
