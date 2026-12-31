// Les imports, pour un éditeur : ceux que l'on peut écrire, ceux qu'il faut ajouter, et ceux qu'il faut récrire quand des
// fichiers changent de nom ou de dossier.
import analysis;
import ast;
import declarations;
import lexer;
import modules;
import names;
import outline;
import project;
import source;
import token;
import type;
import uses;
import workspace;

// Un fichier que l'on pourrait importer.
struct Importable {
    name: string;           // ce qui s'écrit après « import » : engine, si ce paquet montre ce fichier
    own: string;            // pour ce fichier seulement : engine.scene ; vide si l'on ne peut pas l'écrire ici
    path: string;
    isPackage: bool;        // le fichier principal d'un paquet
    isInner: bool;          // son paquet dit ce qu'il montre, et ce fichier n'en est pas : il s'importe, mais ne se propose pas
}

// Tous ceux que le fichier `path` peut importer, et n'importe pas encore. `imports` : ceux qu'il importe déjà.
method(Importable[]) importables(w: Workspace, path: string, imports: string[]) {
    let list: Importable[] = [];
    let around = projectAround(path);
    let folder = around ?? w.rootFor(path, imports);
    let propose = (word: string, folder: string, path: string, isPackage: bool, isShown: bool, isInner: bool) => {
        let name = path.substring(folder.length, path.length - 3).split('/').join(".");
        let own = if (isPackage) word else if (word != "") "${word}.${name}" else name;
        let full = if (isShown) word else own;
        if (!imports.contains(full) && !imports.contains(own) && isImportName(own)) { list.push(Importable { name: full, own: own, path: path, isPackage: isPackage, isInner: isInner }); }
    };
    for (let other in w.filesIn(folder)) { if (other != path) { propose("", folder, other, false, false, false); } }
    if (around == null) { return list; }
    let project = Project { folder: folder, report: Report { }, canDownload: false };
    project.load();
    for (let need in project.root().needs) {
        let rank = need.rank;
        if (rank == null || project.packages[rank].isMissing) { continue; }
        let home = project.packages[rank];
        let given = home.given();
        let files = w.filesIn(home.folder);
        for (let other in files) { propose(need.word, home.folder, other, other == given[0], given.contains(other), home.shows.length > 0 && !given.contains(other)); }
        // Ceux qu'il montre d'un autre paquet
        if (imports.contains(need.word)) { continue; }
        for (let other in given) { if (!files.contains(other)) { list.push(Importable { name: need.word, own: "", path: other, isPackage: false, isInner: false }); } }
    }
    return list;
}

// Ce que ces fichiers montrent à ceux qui les importent. On n'importe pas un programme, qui a son « main » : il ne compte pas.
method(Offer[]) offers(w: Workspace, files: Importable[]) {
    let list: Offer[] = [];
    for (let f in files) {
        let items = w.file(f.path)?.outline() ?? [];
        if (items.any(i => i.name == "main" && i.entry == Entry.Function)) { continue; }
        for (let i in items) { if (!i.isPrivate && i.entry != Entry.Test) { list.push(Offer { file: f, item: i }); } }
    }
    return list;
}

struct Offer {
    file: Importable;
    item: Item;

    // Est-ce une méthode qui s'ajoute à une valeur de ce type ? De ce fichier, on ne connaît que le texte.
    method(bool) suits(type: Type) {
        let host = item.host;
        let base = underlying(type);
        let symbol = base.symbol;
        if (host == "") { return false; }
        if (symbol == null) { return host == typeName(base) || host.length == 3 && host.endsWith("[]") && typeName(base).endsWith("[]"); }
        let name = shortName(host.split("<")[0]);
        return symbol.line().any(c => c.name() == name) || symbol.allInterfaces().any(i => i.name() == name);
    }
}

// Écrit « import name; » à sa place : avec les autres, dans l'ordre alphabétique s'ils y sont déjà.
method(Edit) importEdit(path: string, text: string, name: string) {
    let tokens = Lexer(Source { path: path, text: text }).run();
    let newline = if (text.contains("\r\n")) "\r\n" else "\n";
    let line = "import ${name};";
    let put = (at: int, text: string) => Edit { path: path, span: Span { start: at, length: 0 }, text: text };
    let imports = importsOf(tokens);
    let starts = tokens.filter(t => t.kind == Kind.Import).map(t => t.start);
    if (imports.length > 0 && imports.length == starts.length) {
        let sorted = imports.copy();
        sorted.sort();
        let isSorted = sorted == imports;
        sorted.push(name);
        sorted.sort();
        let rank = sorted.indexOf(name)!;
        if (isSorted && rank < starts.length) { return put(starts[rank], line + newline); }
        return put(endOfLine(text, starts.last()), newline + line);
    }
    // Après ce que dit le fichier de lui-même, mais avant le commentaire de sa première déclaration.
    var at = 0;
    while (at < text.length && text[at] == '/') { at = min(endOfLine(text, at) + newline.length, text.length); }
    let isBlank = at < text.length && text[at] is '\n' or '\r';
    return if (at > 0 && isBlank) put(at, line + newline) else put(0, line + newline + newline);
}

method(int) endOfLine(text: string, at: int) {
    var end = at;
    while (end < text.length && text[end] != '\n' && text[end] != '\r') { end++; }
    return end;
}

// --- Fichiers déplacés --------------------------------------------------------------

// Un fichier, ou un dossier et tout ce qu'il contient, qui change de place.
struct Move {
    from: string;
    to: string;
}

// Ce qu'il faut changer dans les autres fichiers, et dans ceux-là, pour que chaque import trouve encore le sien.
method(Edit[]) editsFor(w: Workspace, moves: Move[]) {
    let files: string[string] = [];         // le nouveau chemin de chaque fichier déplacé
    for (let m in moves) {
        for (let path in w.filesAround(m.from)) {
            let isInside = path.startsWith(m.from + "/");
            if (path == m.from && m.to.endsWith(".gp")) { files[path] = m.to; }
            else if (isInside) { files[path] = m.to + path.substring(m.from.length); }
        }
    }
    if (files.length == 0) { return []; }
    let edits: Edit[] = [];
    let seen: bool[string] = [];
    let paths = files.keys();
    for (let a in w.programsUsing(paths, paths[0], ["import"], [])) {
        for (let m in a.program.modules) {
            let path = m.source.path;
            if (m.isLibrary || seen.contains(path) || m.home.address != "") { continue; }
            seen[path] = true;
            if (m.imports.any(rank => rank != null && files.contains(a.program.modules[rank].source.path))) {
                Rewriter { names: a.namesIn(m), files: files, edits: edits }.run();
            }
        }
    }
    return edits;
}

private class Rewriter {
    let names: Names;
    let files: string[string];
    let edits: Edit[];

    method run() {
        let module = names.module;
        let imports = module.tree.imports;
        let after: string[] = [];           // chaque import, une fois récrit
        for (let i, name in imports) { after.push(newName(module, i) ?? name.text); }
        for (let i, name in imports) { if (after[i] != name.text) { write(name.span, after[i]); } }
        if (after == imports.map(name => name.text)) { return; }

        // cartes.Point : ces mots désignent l'import, en entier ou par le dernier.
        for (var i = 0; i + 1 < names.tokens.length; i++) {
            if (!isFile(i) || isInImport(names.tokens[i].start)) { continue; }
            let start = i;
            while (names.tokens[i + 1].kind == Kind.Dot && isFile(i + 2)) { i += 2; }
            let words = wordsAt(names.tokens, i);
            let k = names.importCalled(words, names.thingAt(i + 2)) ?? continue;
            let last = after[k].split('.').pop();
            let isAlone = after.filter(other => isCalled(other, last)).length == 1;
            let text = if (words.contains(".") || !isAlone) after[k] else last;
            if (text != words) { write(join(names.tokens[start].span(), names.tokens[i].span()), text); }
        }
    }

    private method write(span: Span, text: string) {
        edits.push(Edit { path: names.module.source.path, span: span, text: text });
    }

    private method(bool) isFile(i: int) {
        let thing = if (names.tokens[i].kind == Kind.Name) names.thingAt(i) else null;
        return thing is File;
    }

    private method(bool) isInImport(offset: int) {
        return names.module.tree.imports.any(name => name.span.start <= offset && offset < name.span.end());
    }

    // Ce qu'il faut écrire après « import » pour trouver le même fichier à sa nouvelle place ; null si rien ne change, ou si
    // aucun import ne peut l'atteindre.
    private method(string?) newName(module: Module, i: int) {
        let rank = module.imports[i] ?? return null;
        let target = names.program.modules[rank];
        let to = files[target.source.path] ?? return null;
        let folder = target.home.folder;
        if (!to.startsWith(folder) || !to.endsWith(".gp")) { return null; }
        let path = to.substring(folder.length, to.length - 3).split('/').join(".");
        if (!isImportName(path)) { return null; }
        if (target.home == module.home) { return path; }
        let need = module.home.needs.find(n => n.rank != null && n.rank! == target.home.rank) ?? return null;
        return if (to == target.home.folder + target.home.entryFile()) need.word else "${need.word}.${path}";
    }
}

// Peut-on écrire « import » devant ces mots ? Pas pour mes-couleurs.gp. Un mot du langage convient : match.gp.
method(bool) isImportName(name: string) {
    let source = Source { path: "", text: name };
    let tokens = Lexer(source).run();
    if (source.report.errors > 0 || tokens.length != 2 * name.split('.').length) { return false; }
    for (let i in 0..<tokens.length - 1) {
        let t = tokens[i];
        let isWord = t.text != "" && !(t.text[0] >= '0' && t.text[0] <= '9') && t.kind != Kind.StringText;
        if (if (i % 2 == 0) !isWord else t.kind != Kind.Dot) { return false; }
    }
    return true;
}

test "écrit un import à sa place" {
    let after = (text: string, name: string) => changed(text, [importEdit("jeu.gp", text, name)]);
    check(after("method main() { }", "b") == "import b;\n\nmethod main() { }");
    check(after("// Un jeu.\n\nmethod main() { }", "b") == "// Un jeu.\nimport b;\n\nmethod main() { }");
    check(after("// Lance le jeu.\nmethod main() { }", "b") == "import b;\n\n// Lance le jeu.\nmethod main() { }");
    check(after("// Un jeu.", "b") == "import b;\n\n// Un jeu.");
    check(after("import a;\nimport c; // fin\n\nlet x = 1;", "b") == "import a;\nimport b;\nimport c; // fin\n\nlet x = 1;");
    check(after("import a;\nimport c; // fin\n\nlet x = 1;", "d") == "import a;\nimport c; // fin\nimport d;\n\nlet x = 1;");
    check(after("import c;\nimport a;\n", "b") == "import c;\nimport a;\nimport b;\n");
    check(after("import a;\r\nlet x = 1;", "b") == "import a;\r\nimport b;\r\nlet x = 1;");
}

test "reconnaît ce que l'on peut importer" {
    for (let name in ["cartes", "outils.texte", "é.b", "match", "outils.for"]) { check(isImportName(name)); }
    for (let name in ["mes-cartes", "outils.", "", "2d", "outils.2", "a b", "\"a\"", "a+b"]) { check(!isImportName(name)); }
}

test "suit un fichier qui change de nom" {
    let moved = (text: string, from: string, to: string) => {
        let w = Workspace { };
        w.openFiles["/p/jeu.gp"] = text;
        for (let path in ["/p/cartes.gp", "/p/a/cartes.gp", "/p/b/cartes.gp"]) { w.openFiles[path] = "let CENT = 100;\n"; }
        return changed(text, editsFor(w, [Move { from: from, to: to }]).filter(e => e.path == "/p/jeu.gp"));
    };
    let one = "import a.cartes;\nmethod main() { println(cartes.CENT + a.cartes.CENT); }\n";
    check(moved(one, "/p/a/cartes.gp", "/p/a/jetons.gp") == "import a.jetons;\nmethod main() { println(jetons.CENT + a.jetons.CENT); }\n");
    check(moved(one, "/p/b/cartes.gp", "/p/b/jetons.gp") == one);
    // Deux imports qui finissent maintenant par le même mot
    let two = "import a.cartes;\nimport cartes;\nmethod main() { println(a.cartes.CENT); }\n";
    check(moved(two, "/p/a/cartes.gp", "/p/b/cartes.gp") == two.replace("a.cartes", "b.cartes"));
    let far = "import a.cartes;\nimport b.dames;\nmethod main() { println(dames.CENT + cartes.CENT); }\n";
    let w = Workspace { };
    w.openFiles["/p/jeu.gp"] = far;
    w.openFiles["/p/a/cartes.gp"] = "let CENT = 100;\n";
    w.openFiles["/p/b/dames.gp"] = "let CENT = 100;\n";
    let after = changed(far, editsFor(w, [Move { from: "/p/b/dames.gp", to: "/p/b/cartes.gp" }]).filter(e => e.path == "/p/jeu.gp"));
    check(after == "import a.cartes;\nimport b.cartes;\nmethod main() { println(b.cartes.CENT + a.cartes.CENT); }\n");
}
