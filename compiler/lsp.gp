// « gallop lsp » : répond aux questions d'un éditeur, sur l'entrée et la sortie standard, selon le protocole LSP
// (https://microsoft.github.io/language-server-protocol).
import analysis;
import checker;
import completion;
import fixes;
import hints;
import imports;
import json;
import lexer;
import lookup;
import outline;
import project;
import search;
import signatures;
import source;
import system;
import uses;
import workspace;

// Répond jusqu'à ce que l'éditeur demande de s'arrêter. Renvoie le code de fin de gallop.
method(int) runServer(version: string) {
    let server = Server { version: version };
    while (!server.isDone) {
        let text = readMessage() ?? break;       // l'éditeur s'est arrêté
        let message = parseJson(text);
        if (message != null) { server.receive(message); }
        else { server.refuse(Json.Null, BAD_JSON, "message mal formé"); }
    }
    return if (server.isStopping) 0 else 1;
}

// Un message suit des lignes qui le décrivent, dont sa taille, puis une ligne vide.
private method(string?) readMessage() {
    var size = -1;
    while (true) {
        let line = readLine() ?? return null;
        let parts = line.trim().split(':');
        if (parts.length > 1 && parts[0] is "Content-Length" or "content-length") {
            size = parts[1].trim().toInt() ?? -1;
        }
        if (parts[0] == "" && size >= 0) { return readInput(size); }
    }
}

private method send(message: Json) {
    let text = writeJson(message);
    printf("Content-Length: ${text.length}\r\n\r\n${text}");
}

// Les codes d'erreur du protocole.
private let BAD_JSON = -32700;
private let UNKNOWN_METHOD = -32601;
private let NOT_READY = -32002;
private let IMPOSSIBLE = -32803;    // la demande a un sens, mais ne peut pas aboutir

private let QUICK_FIX = "quickfix"; // la correction d'une erreur

// Ce que le protocole appelle un fichier ouvert : son texte vient de l'éditeur, pas du disque.
private class Document {
    let uri: string;
    let path: string;
    var text: string;
    var analysis: Analysis? = null;     // null si un fichier a changé depuis
    var positions: Positions;
    var files: string[] = [];           // ceux de son programme, d'après la dernière analyse
    var isIncomplete: bool = false;     // un import était introuvable
}

private class Server {
    let version: string;
    let documents: Document[string] = [];   // par leur adresse
    let workspace: Workspace = Workspace { };
    var isReady: bool = false;
    var isStopping: bool = false;
    var isDone: bool = false;
    var problem: string? = null;            // pourquoi la demande en cours ne peut pas aboutir
    var hasSnippets: bool = false;          // l'éditeur sait placer le curseur dans ce qu'il complète

    // --- Messages ---

    method receive(message: Json) {
        let name = message.get("method").text() ?? return;       // la réponse à une question, et le serveur n'en pose pas
        let id = message.get("id");
        let params = message.get("params");
        if (id.isNull()) { notice(name, params); return; }
        if (!isReady && name != "initialize") { refuse(id, NOT_READY, "« initialize » doit venir d'abord"); return; }
        problem = null;
        let result = answer(name, params);
        if (problem != null) { refuse(id, IMPOSSIBLE, problem!); return; }
        if (result == null) { refuse(id, UNKNOWN_METHOD, "demande inconnue : ${name}"); return; }
        send(Json.Object(["jsonrpc": Json.Text("2.0"), "id": id, "result": result]));
    }

    method refuse(id: Json, code: int, text: string) {
        let error = Json.Object(["code": jsonOf(code), "message": Json.Text(text)]);
        send(Json.Object(["jsonrpc": Json.Text("2.0"), "id": id, "error": error]));
    }

    // Ce que l'éditeur annonce sans attendre de réponse.
    method notice(name: string, params: Json) {
        if (name == "exit") { isDone = true; }
        if (!isReady) { return; }
        let file = params.get("textDocument");
        let uri = file.get("uri").text() ?? "";
        match (name) {
            "textDocument/didOpen" => open(uri, file.get("text").text() ?? "");
            "textDocument/didChange" => {
                let changes = params.get("contentChanges").items();
                if (changes.length > 0) { change(uri, changes.last().get("text").text() ?? ""); }
            }
            "textDocument/didSave" => recheck([pathOf(uri)]);
            "textDocument/didClose" => close(uri);
            "workspace/didChangeWatchedFiles" => {
                let paths = params.get("changes").items().map(c => pathOf(c.get("uri").text() ?? ""));
                recheck(paths.filter(p => !workspace.openFiles.contains(p)));     // l'éditeur donne déjà le texte des autres
            }
            "workspace/didChangeWorkspaceFolders" => {
                let uris = (field: string) => params.get("event").get(field).items().map(f => f.get("uri").text() ?? "");
                openFolders(uris("added"), uris("removed"));
            }
            else => {}
        }
    }

    // Les dossiers que l'éditeur montre : c'est là que l'on cherche les utilisations d'un nom.
    method openFolders(added: string[], removed: string[]) {
        let folders = added.map(uri => folderPath(uri)).filter(f => f != "");
        let closed = removed.map(uri => folderPath(uri));
        workspace.folders = workspace.folders.filter(f => !closed.contains(f) && !folders.contains(f));
        workspace.folders.pushAll(folders);
    }

    // La réponse à une demande ; null si le serveur ne la connaît pas.
    method(Json?) answer(name: string, params: Json) {
        if (name == "initialize") { return initialize(params); }
        if (name == "shutdown") { isStopping = true; return Json.Null; }
        if (name == "workspace/willRenameFiles") { return movedFiles(params); }
        if (name == "workspace/symbol") { return searchAll(params.get("query").text() ?? ""); }
        let d = documents[params.get("textDocument").get("uri").text() ?? ""];
        let position = params.get("position");
        return match (name) {
            "textDocument/hover" => if (d != null) hover(d, d.positions.offsetOf(position)) else Json.Null;
            "textDocument/definition" => if (d != null) definition(d, d.positions.offsetOf(position)) else Json.Null;
            "textDocument/references" => if (d != null) references(d, d.positions.offsetOf(position), params) else Json.Null;
            "textDocument/documentHighlight" => if (d != null) highlights(d, d.positions.offsetOf(position)) else Json.Null;
            "textDocument/prepareRename" => if (d != null) prepareRename(d, d.positions.offsetOf(position)) else Json.Null;
            "textDocument/rename" => if (d != null) renamed(d, d.positions.offsetOf(position), params) else Json.Null;
            "textDocument/completion" => if (d != null) completions(d, d.positions.offsetOf(position)) else Json.Null;
            "textDocument/signatureHelp" => if (d != null) usages(d, d.positions.offsetOf(position)) else Json.Null;
            "textDocument/inlayHint" => if (d != null) types(d, d.positions.span(params.get("range"))) else Json.Null;
            "textDocument/codeAction" => if (d != null) actions(d, params) else Json.Null;
            "textDocument/documentSymbol" => if (d != null) symbols(d, ready(d).outline()) else Json.Null;
            "textDocument/codeLens" => if (d != null) lenses(d) else Json.Null;
            else => null;
        };
    }

    method(Json) initialize(params: Json) {
        isReady = true;
        let item = params.get("capabilities").get("textDocument").get("completion").get("completionItem");
        hasSnippets = item.get("snippetSupport").isTrue();
        let opened = params.get("workspaceFolders").items().map(f => f.get("uri").text() ?? "");
        let root = params.get("rootUri").text();
        if (opened.length == 0 && root != null) { opened.push(root); }
        openFolders(opened, []);
        return Json.Object([
            "capabilities": Json.Object([
                "textDocumentSync": Json.Object([
                    "openClose": Json.Bool(true), "change": jsonOf(1), "save": Json.Bool(true)     // 1 : tout le texte
                ]),
                "hoverProvider": Json.Bool(true),
                "definitionProvider": Json.Bool(true),
                "referencesProvider": Json.Bool(true),
                "documentHighlightProvider": Json.Bool(true),
                "renameProvider": Json.Object(["prepareProvider": Json.Bool(true)]),
                "signatureHelpProvider": Json.Object(["triggerCharacters": Json.List([Json.Text("("), Json.Text(",")])]),
                "inlayHintProvider": Json.Bool(true),
                "workspaceSymbolProvider": Json.Bool(true),
                "codeActionProvider": Json.Object(["codeActionKinds": Json.List([Json.Text(QUICK_FIX)])]),
                "documentSymbolProvider": Json.Bool(true),
                "codeLensProvider": Json.Object([]),
                "completionProvider": Json.Object(["triggerCharacters": Json.List([Json.Text(".")])]),
                "workspace": Json.Object([
                    "workspaceFolders": Json.Object(["supported": Json.Bool(true), "changeNotifications": Json.Bool(true)]),
                    "fileOperations": Json.Object(["willRename": Json.Object(["filters": Json.List([
                        Json.Object(["pattern": Json.Object(["glob": Json.Text("**/*.gp"), "matches": Json.Text("file")])]),
                        Json.Object(["pattern": Json.Object(["glob": Json.Text("**"), "matches": Json.Text("folder")])])
                    ])])])
                ])
            ]),
            "serverInfo": Json.Object(["name": Json.Text("gallop"), "version": Json.Text(version)])
        ]);
    }

    // --- Fichiers ouverts ---

    method open(uri: string, text: string) {
        let d = Document { uri: uri, path: pathOf(uri), text: text, positions: Positions(text) };
        documents[uri] = d;
        workspace.openFiles[d.path] = text;
        forget();
        ready(d);
    }

    method change(uri: string, text: string) {
        let d = documents[uri] ?? return;
        d.text = text;
        d.positions = Positions(text);
        workspace.openFiles[d.path] = text;
        forget();
        ready(d);
    }

    method close(uri: string) {
        let d = documents[uri] ?? return;
        documents.remove(uri);
        workspace.openFiles.remove(d.path);
        forget();
        publish(uri, []);
    }

    // Toutes les analyses datent d'avant le dernier changement : elles seront refaites au besoin.
    method forget() { for (let uri, d in documents) { d.analysis = null; } }

    // L'analyse de ce fichier. Une analyse neuve publie aussi ses erreurs.
    method(Analysis) ready(d: Document) {
        let known = d.analysis;
        if (known != null) { return known; }
        let a = analyseFile(d.path, d.text, workspace.openFiles, null);
        d.analysis = a;
        d.files = a.program.modules.map(m => m.source.path);
        d.isIncomplete = a.program.modules.any(m => m.imports.any(rank => rank == null));
        publish(d.uri, diagnostics(d, a));
        return a;
    }

    // Ces fichiers ont changé sur le disque : que deviennent ceux qui s'en servent ?
    method recheck(paths: string[]) {
        if (paths.length == 0) { return; }
        let hasProject = paths.any(p => isProjectFile(p));      // les paquets ne sont peut-être plus les mêmes
        for (let uri, d in documents) {
            if (d.isIncomplete || hasProject || paths.any(p => d.files.contains(p) && p != d.path)) {
                d.analysis = null;
                ready(d);
            }
        }
    }

    // --- Erreurs ---

    method publish(uri: string, list: Json[]) {
        let params = Json.Object(["uri": Json.Text(uri), "diagnostics": Json.List(list)]);
        send(Json.Object([
            "jsonrpc": Json.Text("2.0"), "method": Json.Text("textDocument/publishDiagnostics"), "params": params
        ]));
    }

    // Les messages de ce fichier. Ceux d'un fichier importé se résument à un seul, sur l'import.
    method(Json[]) diagnostics(d: Document, a: Analysis) {
        let list: Json[] = [];
        let broken: int[string] = [];   // le nombre d'erreurs des autres fichiers
        for (let i, m in a.messages) {
            if (m.severity == Severity.Note) { continue; }
            if (m.path != d.path) {
                if (m.severity == Severity.Error) { (broken[m.path] ?? 0) += 1; }
                continue;
            }
            let related: Json[] = [];
            for (var j = i + 1; j < a.messages.length && a.messages[j].severity == Severity.Note; j++) {
                related.push(relatedTo(a.messages[j]));
            }
            list.push(diagnostic(d.positions.underline(m.span), m.severity, m.text, related));
        }
        for (let path, count in broken) {
            let span = if (isProjectFile(path)) startOf(a) else importLeadingTo(a, path);
            if (span == null) { continue; }
            let text = "« ${path.split('/').pop()} » contient ${count} erreur${plural(count)}";
            let related = a.messages.filter(m => m.path == path && m.severity == Severity.Error).map(m => relatedTo(m));
            list.push(diagnostic(d.positions.underline(span), Severity.Error, text, related));
        }
        return list;
    }

    method(Json) diagnostic(range: Json, severity: Severity, text: string, related: Json[]) {
        return Json.Object([
            "tags": Json.List(if (severity == Severity.Unused) [jsonOf(1)] else []),          // « Unnecessary » : l'éditeur le grise
            "range": range, "severity": jsonOf(if (severity == Severity.Error) 1 else 2),
            "source": Json.Text("gallop"), "message": Json.Text(text), "relatedInformation": Json.List(related)
        ]);
    }

    method(Json) relatedTo(m: Message) {
        let location = Json.Object(["uri": Json.Text(uriOf(m.path)), "range": Positions(m.content).underline(m.span)]);
        return Json.Object(["location": location, "message": Json.Text(m.text)]);
    }

    // Là où montrer une faute de gallop.toml : le premier import, sinon le premier mot.
    method(Span?) startOf(a: Analysis) {
        let imports = a.module().tree.imports;
        return if (imports.length > 0) imports[0].span else a.tokens[0].span();
    }

    // L'import de ce fichier par lequel on arrive à celui-là, directement ou non.
    method(Span?) importLeadingTo(a: Analysis, path: string) {
        let module = a.module();
        for (let i, rank in module.imports) {
            if (rank == null || i >= module.tree.imports.length) { continue; }
            let seen = [rank];
            for (var next = 0; next < seen.length; next++) {
                let m = a.program.modules[seen[next]];
                if (m.source.path == path) { return module.tree.imports[i].span; }
                for (let other in m.imports) { if (other != null && !seen.contains(other)) { seen.push(other); } }
            }
        }
        return null;
    }

    // --- Réponses ---

    method(Json) hover(d: Document, offset: int) {
        let a = ready(d);
        let description = describeAt(a, offset) ?? return Json.Null;
        let fields: Json[string] = ["contents": markdown(description.code, description.text)];
        let i = a.nameAt(offset);
        if (i != null) { fields["range"] = d.positions.range(a.tokens[i].span()); }
        return Json.Object(fields);
    }

    method(Json) markdown(code: string, text: string) {
        let parts: string[] = [];
        if (code != "") { parts.push("```gallop\n${code}\n```"); }
        if (text != "") { parts.push(text); }
        return Json.Object(["kind": Json.Text("markdown"), "value": Json.Text(parts.join("\n\n"))]);
    }

    method(Json) definition(d: Document, offset: int) {
        let a = ready(d);
        let thing = findThing(a, offset);
        let place = if (thing != null) placeOf(a, thing) else null;
        if (place == null) { return Json.Null; }
        let source = place.module.source;
        return Json.Object(["uri": Json.Text(uriOf(source.path)), "range": Positions(source.text).range(place.span)]);
    }

    // Tous les endroits qui parlent de ce nom, sa déclaration comprise si l'éditeur le demande.
    method(Json) references(d: Document, offset: int, params: Json) {
        let isWhole = params.get("context").get("includeDeclaration").isTrue();
        let places = Places { server: this };
        return Json.List(usesOf(workspace, ready(d), offset).filter(u => isWhole || !u.isDeclaration).map(u => places.of(u.path, u.span)));
    }

    method(Json) highlights(d: Document, offset: int) {
        return Json.List(usesHere(ready(d), offset).map(u => Json.Object(["range": d.positions.range(u.span)])));
    }

    // L'éditeur demande d'abord si le nom peut changer, pour ne pas en faire écrire un autre pour rien.
    method(Json) prepareRename(d: Document, offset: int) {
        let a = ready(d);
        problem = whyFixed(a, offset);
        if (problem != null) { return Json.Null; }
        let token = a.tokens[a.nameAt(offset)!];
        return Json.Object(["range": d.positions.range(token.span()), "placeholder": Json.Text(token.text)]);
    }

    method(Json) renamed(d: Document, offset: int, params: Json) {
        let result = rename(workspace, ready(d), offset, params.get("newName").text() ?? "");
        problem = result.problem;
        return if (problem == null) changes(result.edits) else Json.Null;
    }

    // Ce que propose l'ampoule de l'éditeur.
    method(Json) actions(d: Document, params: Json) {
        let wanted = params.get("context").get("only").items().map(k => k.text() ?? "");
        if (wanted.length > 0 && !wanted.contains(QUICK_FIX) && !wanted.contains("")) { return Json.List([]); }
        let found = corrections(workspace, ready(d), d.positions.span(params.get("range")));
        return Json.List(found.map(c => Json.Object([
            "title": Json.Text(c.title), "kind": Json.Text(QUICK_FIX), "edit": changes(c.edits),
            "diagnostics": Json.List([diagnostic(d.positions.underline(c.problem.span), c.problem.severity, c.problem.text, [])]),
            "isPreferred": Json.Bool(found.filter(other => other.problem.span == c.problem.span).length == 1)
        ])));
    }

    // Les paramètres de la méthode que l'on appelle.
    method(Json) usages(d: Document, offset: int) {
        let help = helpAt(workspace, d.path, d.text, offset) ?? return Json.Null;
        let list = help.usages.map(u => {
            let columns = Positions(u.text);
            let ends = (p: Span) => Json.List([p.start, p.end()].map(at => columns.of(at).get("character")));
            let fields: Json[string] = [
                "label": Json.Text(u.text), "parameters": Json.List(u.params.map(p => Json.Object(["label": ends(p)])))
            ];
            if (u.help != "") { fields["documentation"] = markdown("", u.help); }
            return Json.Object(fields);
        });
        return Json.Object(["signatures": Json.List(list), "activeSignature": jsonOf(help.best), "activeParameter": jsonOf(help.param)]);
    }

    // Les types à afficher dans le code. Un double-clic les y écrit.
    method(Json) types(d: Document, area: Span) {
        return Json.List(hintsIn(ready(d), area).map(h => {
            let fields: Json[string] = ["position": d.positions.of(h.at), "label": Json.Text(": ${h.text}"), "kind": jsonOf(1)];
            let edit = Edit { path: d.path, span: Span { start: h.at, length: 0 }, text: ": ${h.text}" };
            if (h.isWritable) { fields["textEdits"] = Json.List([textEdit(d.positions, edit)]); }
            return Json.Object(fields);
        }));
    }

    method(Json) searchAll(letters: string) {
        let files: bool[string] = [];
        for (let path in workspace.filesAround("")) { files[path] = true; }
        if (files.length == 0) { for (let uri, d in documents) { for (let path in workspace.filesAround(d.path)) { files[path] = true; } } }
        let places = Places { server: this };
        return Json.List(search(workspace, files.keys(), letters).map(f => Json.Object([
            "name": Json.Text(f.name), "kind": jsonOf(symbolKind(f.entry)), "location": places.of(f.path, f.span),
            "containerName": Json.Text(f.container)
        ])));
    }

    method(Json) textEdit(positions: Positions, e: Edit) {
        return Json.Object(["range": positions.range(e.span), "newText": Json.Text(e.text)]);
    }

    // Avant que l'éditeur donne un autre nom à des fichiers : ce qui change dans ceux qui les importent.
    method(Json) movedFiles(params: Json) {
        let moves = params.get("files").items().map(f => Move {
            from: pathOf(f.get("oldUri").text() ?? ""), to: pathOf(f.get("newUri").text() ?? "")
        });
        return changes(editsFor(workspace, moves.filter(m => isWholePath(m.from) && isWholePath(m.to))));
    }

    // Des textes à changer dans plusieurs fichiers.
    method(Json) changes(edits: Edit[]) {
        let files: Json[][string] = [];
        let places = Places { server: this };
        for (let e in edits) {
            let uri = uriOf(e.path);
            if (!files.contains(uri)) { files[uri] = []; }
            files[uri]!.push(textEdit(places.positions(e.path), e));
        }
        let all: Json[string] = [];
        for (let uri, list in files) { all[uri] = Json.List(list); }
        return Json.Object(["changes": Json.Object(all)]);
    }

    method(Json) completions(d: Document, offset: int) {
        var start = offset;
        while (start > 0 && isInName(d.text[start - 1])) { start--; }
        let range = d.positions.range(Span { start: start, length: offset - start });
        let found = complete(workspace, d.path, d.text, offset);
        let imports: Json[string] = [];     // ce que chacun écrit, qui sert à beaucoup de noms
        for (let s in found) {
            let name = s.needed;
            if (name != null && !imports.contains(name)) { imports[name] = textEdit(d.positions, importEdit(d.path, d.text, name)); }
        }
        return Json.List(found.map(s => item(s, range, imports)));
    }

    method(Json) item(s: Suggestion, range: Json, imports: Json[string]) {
        let text = if (hasSnippets) s.insert else s.insert.replace("$0", "");
        let fields: Json[string] = [
            "label": Json.Text(s.label), "kind": jsonOf(itemKind(s.sort)),
            "sortText": Json.Text("${s.rank}${s.label}"), "filterText": Json.Text(s.label),
            "insertTextFormat": jsonOf(if (hasSnippets) 2 else 1),
            "textEdit": Json.Object(["range": range, "newText": Json.Text(text)])
        ];
        let isShort = !s.detail.contains('\n');
        if (isShort && s.detail != "") { fields["detail"] = Json.Text(s.detail); }
        let code = if (isShort) "" else s.detail;
        if (code != "" || s.help != "") { fields["documentation"] = markdown(code, s.help); }
        let needed = s.needed;
        if (needed != null) {
            fields["labelDetails"] = Json.Object(["description": Json.Text("import ${needed}")]);
            fields["sortText"] = Json.Text("${s.rank}${s.label} ${needed}");
            fields["additionalTextEdits"] = Json.List([imports[needed]!]);
        }
        return Json.Object(fields);
    }

    method(Json) symbols(d: Document, items: Item[]) {
        return Json.List(items.map(i => Json.Object([
            "name": Json.Text(i.fullName()), "detail": Json.Text(i.detail), "kind": jsonOf(symbolKind(i.entry)),
            "range": d.positions.range(i.span), "selectionRange": d.positions.range(i.nameSpan),
            "children": symbols(d, i.children)
        ])));
    }

    // Les boutons au-dessus de main et de chaque test. L'éditeur doit connaître ces deux commandes.
    method(Json) lenses(d: Document) {
        let list: Json[] = [];
        for (let i in ready(d).outline()) {
            if (i.entry == Entry.Test) { list.push(lens(d, i, "▶ Tester", "gallop.test")); }
            else if (i.entry == Entry.Function && i.name == "main") {
                list.push(lens(d, i, "▶ Lancer", "gallop.run"));
                list.push(lens(d, i, "Déboguer", "gallop.debug"));
            }
        }
        return Json.List(list);
    }

    method(Json) lens(d: Document, i: Item, title: string, command: string) {
        let action = Json.Object([
            "title": Json.Text(title), "command": Json.Text(command), "arguments": Json.List([Json.Text(d.uri)])
        ]);
        return Json.Object(["range": d.positions.range(i.nameSpan), "command": action]);
    }

    // L'adresse d'un fichier : celle que l'éditeur emploie s'il l'a ouvert.
    method(string) uriOf(path: string) {
        for (let uri, d in documents) { if (d.path == path) { return uri; } }
        return fileUri(path);
    }
}

// Traduit des endroits de plusieurs fichiers ; chacun n'est lu qu'une fois.
private class Places {
    let server: Server;
    let known: Positions[string] = [];

    method(Positions) positions(path: string) {
        let before = known[path];
        if (before != null) { return before; }
        let positions = Positions(server.workspace.file(path)?.text ?? "");
        known[path] = positions;
        return positions;
    }

    method(Json) of(path: string, span: Span) {
        return Json.Object(["uri": Json.Text(server.uriOf(path)), "range": positions(path).range(span)]);
    }
}

// Les numéros que le protocole donne aux icônes.
private method(int) symbolKind(entry: Entry) {
    return match (entry) {
        Class => 5; Method => 6; Field => 8; Constructor => 9; Enum => 10; Interface => 11; Function => 12;
        Constant => 14; Case => 22; Struct => 23; Test => 24;
    };
}

private method(int) itemKind(sort: Sort) {
    return match (sort) {
        Method => 2; Function => 3; Field => 5; Variable => 6; Class => 7; Interface => 8; Enum => 13; Keyword => 14; Type => 25;
        Case => 20; Constant => 21; Struct => 22; Package => 9; File => 17;
    };
}

// --- Adresses -----------------------------------------------------------------------

private let FILE = "file://";
private let UNCHANGED = "/-._~";    // avec les lettres et les chiffres sans accent

// file:///home/Mes%20jeux/%C3%A9t%C3%A9.gp -> /home/Mes jeux/été.gp ; une autre adresse reste ce qu'elle est.
private method(string) pathOf(uri: string) {
    if (!uri.startsWith(FILE)) { return uri; }
    let parts = uri.substring(FILE.length).split('%');
    let bytes = parts[0].toBytes();
    for (let part in parts.slice(1)) {
        let value = if (part.length < 2 || part[0] < '0') null else part.substring(0, 2).toInt(16);    // ni « + », ni « - »
        if (value == null) { return uri; }
        bytes.push(value);
        bytes.pushAll(part.substring(2).toBytes());
    }
    let path = bytes.toText() ?? return uri;
    // file:///c%3A/jeux -> C:/jeux
    return if (ON_WINDOWS && path.startsWith("/") && isWholePath(path.substring(1))) plainPath(path.substring(1)) else path;
}

// Avec son « / » final ; vide si ce n'est pas un dossier de cet ordinateur.
private method(string) folderPath(uri: string) {
    let path = pathOf(uri);
    return if (!isWholePath(path)) "" else if (path.endsWith("/")) path else "${path}/";
}

private method(string) fileUri(path: string) {
    if (!isWholePath(path)) { return path; }
    var uri = FILE;
    // Un éditeur écrit la lettre du disque en minuscule.
    for (let c in if (path.startsWith("/")) path else "/${path.substring(0, 1).toLower()}${path.substring(1)}") {
        if (c < '\u{80}' && isInName(c) || UNCHANGED.contains(c)) { uri += c; continue; }
        for (let b in "${c}".toBytes()) { uri += "%${b.toHex(2).toUpper()}"; }
    }
    return uri;
}

test "traduit les adresses" {
    let pairs: string[string] = [
        "/home/a/jeu.gp": "file:///home/a/jeu.gp",
        "/Mes jeux/été 100%.gp": "file:///Mes%20jeux/%C3%A9t%C3%A9%20100%25.gp",
        "/字/😀~(1).gp": "file:///%E5%AD%97/%F0%9F%98%80~%281%29.gp",
    ];
    for (let path, uri in pairs) {
        check(fileUri(path) == uri);
        check(pathOf(uri) == path);
    }
    check(pathOf("file:///a%3ab/c%c3%a9.gp") == "/a:b/cé.gp");
    check(pathOf("untitled:Untitled-1") == "untitled:Untitled-1");
    check(pathOf("file:///a%zz") == "file:///a%zz");
    check(pathOf("file:///a%") == "file:///a%");
    check(pathOf("file:///a%+5b") == "file:///a%+5b" && pathOf("file:///a%-1") == "file:///a%-1");
    check(pathOf("file:///a%FF") == "file:///a%FF");
}
