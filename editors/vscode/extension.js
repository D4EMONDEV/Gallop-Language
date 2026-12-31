// L'extension Gallop : relie VS Code à « gallop lsp », lance les programmes et les tests dans le terminal, et les suit pas à pas avec « gallop debug ».
"use strict";
const fs = require("fs");
const net = require("net");
const os = require("os");
const path = require("path");
const { pipeline } = require("stream");
const vscode = require("vscode");
const { Client } = require("./client");

const LANGUAGE = "gallop";
const SCHEMES = ["file", "untitled"];   // pas l'ancienne version d'un fichier, que montre git
const isOurs = (document) => document.languageId === LANGUAGE && SCHEMES.includes(document.uri.scheme);

const CHANGE_DELAY = 150;       // millisecondes sans frappe avant de vérifier
const MAX_STOPS = 4;            // arrêts du serveur en STOP_PERIOD avant de renoncer
const STOP_PERIOD = 60 * 1000;
const IS_WINDOWS = process.platform === "win32";

// --- Le programme gallop ---

function gallopPath() {
    const chosen = vscode.workspace.getConfiguration("gallop").get("path", "").trim();
    if (chosen) return chosen.startsWith("~/") ? path.join(os.homedir(), chosen.slice(2)) : chosen;
    const folders = (process.env.PATH || "").split(path.delimiter).filter((f) => path.isAbsolute(f));
    folders.push(path.join(os.homedir(), ".local/bin"));    // là où « make install » le place
    for (const folder of folders) {
        const file = path.join(folder, IS_WINDOWS ? "gallop.exe" : "gallop");
        try {
            fs.accessSync(file, fs.constants.X_OK);
            if (fs.statSync(file).isFile()) return file;
        } catch { /* pas dans ce dossier */ }
    }
    return null;
}

async function showMissing(text) {
    const settings = "Ouvrir les réglages";
    const answer = await vscode.window.showErrorMessage(text, settings);
    if (answer === settings) vscode.commands.executeCommand("workbench.action.openSettings", "gallop.path");
}

const NOT_FOUND = "Je ne trouve pas le programme « gallop ». Installe-le, ou donne son chemin.";

// --- Les réponses de gallop lsp, pour VS Code ---

const toPosition = (p) => new vscode.Position(p.line, p.character);
const toRange = (r) => new vscode.Range(toPosition(r.start), toPosition(r.end));
const toLocation = (l) => new vscode.Location(vscode.Uri.parse(l.uri), toRange(l.range));

function toDiagnostic(d) {
    const result = new vscode.Diagnostic(toRange(d.range), d.message, d.severity - 1);
    result.source = d.source;
    result.relatedInformation = d.relatedInformation.map(
        (r) => new vscode.DiagnosticRelatedInformation(toLocation(r.location), r.message));
    return result;
}

function toSymbol(s) {
    const result = new vscode.DocumentSymbol(s.name, s.detail, s.kind - 1, toRange(s.range), toRange(s.selectionRange));
    result.children = s.children.map(toSymbol);
    return result;
}

const toTextEdit = (e) => new vscode.TextEdit(toRange(e.range), e.newText);

function toWorkspaceEdit(edit) {
    const result = new vscode.WorkspaceEdit();
    for (const [uri, edits] of Object.entries(edit.changes)) result.set(vscode.Uri.parse(uri), edits.map(toTextEdit));
    return result;
}

function toAction(a, shown) {
    const result = new vscode.CodeAction(a.title, vscode.CodeActionKind.QuickFix);
    result.edit = toWorkspaceEdit(a.edit);
    result.isPreferred = a.isPreferred;
    const texts = a.diagnostics.map((d) => d.message);
    result.diagnostics = shown.filter((d) => texts.includes(d.message));
    return result;
}

function toSignature(s) {
    const result = new vscode.SignatureInformation(s.label, s.documentation && new vscode.MarkdownString(s.documentation.value));
    result.parameters = s.parameters.map((p) => new vscode.ParameterInformation(p.label));
    return result;
}

// `before` : la bulle déjà affichée. La méthode que l'on y a choisie avec les flèches le reste.
function toHelp(h, before) {
    const result = new vscode.SignatureHelp();
    result.signatures = h.signatures.map(toSignature);
    result.activeSignature = h.activeSignature;
    result.activeParameter = h.activeParameter;
    const chosen = before?.signatures[before.activeSignature]?.label;
    const at = h.signatures.findIndex((s) => s.label === chosen && s.parameters.length > h.activeParameter);
    if (at >= 0) result.activeSignature = at;
    return result;
}

function toHint(h) {
    const result = new vscode.InlayHint(toPosition(h.position), h.label, vscode.InlayHintKind.Type);
    if (h.textEdits) result.textEdits = h.textEdits.map(toTextEdit);
    return result;
}

function toItem(i) {
    const label = i.labelDetails ? { label: i.label, description: i.labelDetails.description } : i.label;
    const result = new vscode.CompletionItem(label, i.kind - 1);
    result.range = toRange(i.textEdit.range);
    result.insertText = new vscode.SnippetString(i.textEdit.newText);
    result.sortText = i.sortText;
    result.filterText = i.filterText;
    result.detail = i.detail;
    if (i.documentation) result.documentation = new vscode.MarkdownString(i.documentation.value);
    if (i.additionalTextEdits) result.additionalTextEdits = i.additionalTextEdits.map(toTextEdit);
    // Entre les parenthèses qui viennent de s'écrire, les paramètres se montrent aussitôt.
    if (i.textEdit.newText.endsWith("($0)")) result.command = { command: "editor.action.triggerParameterHints", title: "" };
    return result;
}

const toFolder = (f) => ({ uri: f.uri.toString(), name: f.name });
const showsTypes = (document) => vscode.workspace.getConfiguration("gallop", document).get("showTypes", true);

// --- Le serveur, et les fichiers ouverts ---

class Session {
    constructor(diagnostics, log) {
        this.diagnostics = diagnostics;
        this.log = log;
        this.client = null;
        this.stops = [];                // quand le serveur s'est arrêté tout seul
        this.opened = new Set();        // les fichiers que le serveur connaît
        this.pending = new Map();       // les textes changés, pas encore envoyés
        this.timer = null;
        this.lensesChanged = new vscode.EventEmitter();
        this.typesChanged = new vscode.EventEmitter();
    }

    start() {
        const program = gallopPath();
        if (!program) return showMissing(NOT_FOUND);
        this.log.appendLine(`Lance ${program} lsp`);
        const client = new Client(program, {
            notice: (method, params) => this.notice(method, params),
            stopped: (problem) => this.stopped(client, program, problem),
        });
        this.client = client;
        this.opened.clear();
        client.ask("initialize", {
            processId: process.pid,
            rootUri: null,
            workspaceFolders: (vscode.workspace.workspaceFolders || []).map(toFolder),
            capabilities: { textDocument: { completion: { completionItem: { snippetSupport: true } } } },
        }).catch(() => {});
        client.tell("initialized", {});
        for (const document of vscode.workspace.textDocuments) this.open(document);
        this.refresh();
    }

    stop() {
        clearTimeout(this.timer);
        this.pending.clear();
        if (this.client) this.client.close();
        this.client = null;
        this.diagnostics.clear();
    }

    restart() {
        this.stop();
        this.stops = [];
        this.start();
    }

    stopped(client, program, problem) {
        if (client !== this.client) return;
        this.client = null;
        this.diagnostics.clear();
        this.log.appendLine(`Arrêt (${problem.code}) ${problem.text}`);
        if (problem.code === "ENOENT" || problem.code === "EACCES") {
            return showMissing(`Je n'arrive pas à lancer « ${program} ».`);
        }
        if (problem.text.includes("« lsp »")) {
            return showMissing(`« ${program} » est trop ancien pour aider l'éditeur : mets-le à jour avec « make install ».`);
        }
        const now = Date.now();
        this.stops = this.stops.filter((t) => now - t < STOP_PERIOD);
        this.stops.push(now);
        if (this.stops.length < MAX_STOPS) return this.start();
        const again = "Relancer";
        vscode.window.showErrorMessage("gallop lsp s'arrête sans cesse : les erreurs ne sont plus soulignées.", again)
            .then((answer) => { if (answer === again) this.restart(); });
    }

    notice(method, params) {
        if (method !== "textDocument/publishDiagnostics") return;
        this.diagnostics.set(vscode.Uri.parse(params.uri), params.diagnostics.map(toDiagnostic));
    }

    open(document) {
        if (!isOurs(document) || !this.client) return;
        const uri = document.uri.toString();
        this.opened.add(uri);
        this.client.tell("textDocument/didOpen", {
            textDocument: { uri, languageId: LANGUAGE, version: document.version, text: document.getText() },
        });
    }

    change(document) {
        const uri = document.uri.toString();
        if (!this.opened.has(uri) || !this.client) return;
        this.pending.set(uri, document);
        clearTimeout(this.timer);
        this.timer = setTimeout(() => {
            this.flush();
            this.refresh();
        }, CHANGE_DELAY);
    }

    // Ce que VS Code garde affiché n'est plus à jour.
    refresh() {
        this.lensesChanged.fire();
        this.typesChanged.fire();
    }

    // Envoie les textes changés. À faire avant chaque demande, qui parle du texte d'à présent.
    flush() {
        clearTimeout(this.timer);
        for (const [uri, document] of this.pending) {
            this.client?.tell("textDocument/didChange", {
                textDocument: { uri, version: document.version }, contentChanges: [{ text: document.getText() }],
            });
        }
        this.pending.clear();
    }

    save(document) {
        const uri = document.uri.toString();
        if (!this.opened.has(uri)) return;
        this.flush();
        this.client?.tell("textDocument/didSave", { textDocument: { uri } });
    }

    close(document) {
        // Son langage a pu changer entre-temps : seul compte ce que le serveur connaît.
        const uri = document.uri.toString();
        this.pending.delete(uri);
        if (this.opened.delete(uri)) this.client?.tell("textDocument/didClose", { textDocument: { uri } });
    }

    fileChanged(uri, type) {
        this.client?.tell("workspace/didChangeWatchedFiles", { changes: [{ uri: uri.toString(), type }] });
    }

    foldersChanged(event) {
        this.client?.tell("workspace/didChangeWorkspaceFolders", {
            event: { added: event.added.map(toFolder), removed: event.removed.map(toFolder) },
        });
    }

    // La réponse à une demande sur un fichier. Si le serveur refuse, l'erreur dit pourquoi.
    async demand(method, document, position, others) {
        if (!this.client) return null;
        this.flush();
        const params = { textDocument: { uri: document.uri.toString() }, ...others };
        if (position) params.position = { line: position.line, character: position.character };
        return this.client.ask(`textDocument/${method}`, params);
    }

    // De même ; null si le serveur n'en donne pas.
    async ask(method, document, position, others) {
        try {
            return await this.demand(method, document, position, others);
        } catch (error) {
            this.log.appendLine(`${method} : ${error.message}`);
            return null;
        }
    }

    // De même, sans parler d'un fichier en particulier.
    async askAll(method, params) {
        if (!this.client) return null;
        this.flush();
        try {
            return await this.client.ask(`workspace/${method}`, params);
        } catch (error) {
            this.log.appendLine(`${method} : ${error.message}`);
            return null;
        }
    }

    // Des fichiers vont changer de nom ou de dossier : les imports à récrire.
    async moved(files) {
        const edit = await this.askAll("willRenameFiles", {
            files: files.map((f) => ({ oldUri: f.oldUri.toString(), newUri: f.newUri.toString() })),
        });
        return edit ? toWorkspaceEdit(edit) : new vscode.WorkspaceEdit();
    }
}

// --- Lancer et Tester ---

const running = new Map();     // les programmes lancés, par nom de tâche

async function execute(command, uri) {
    const document = await targetOf(uri);
    if (!document) return;
    const program = gallopPath();
    if (!program) return showMissing(NOT_FOUND);
    await launch(program, command, document.uri.fsPath, [], [], null);
}

// Lance gallop dans un terminal. `options` : avant le fichier ; `args` : après, pour le programme. `cwd` : null pour le dossier ouvert.
async function launch(program, command, file, options, args, cwd) {
    const folder = vscode.workspace.getWorkspaceFolder(vscode.Uri.file(file));
    const name = `${command} ${path.basename(file)}`;
    const task = new vscode.Task(
        { type: "gallop", command, file }, folder || vscode.TaskScope.Global, name, "gallop",
        new vscode.ProcessExecution(program, [command, ...options, file, ...args], { cwd: cwd || (folder ? folder.uri.fsPath : path.dirname(file)) }));
    task.presentationOptions = {
        reveal: vscode.TaskRevealKind.Always, panel: vscode.TaskPanelKind.Dedicated,
        focus: command !== "test", clear: true, showReuseMessage: false,     // le programme peut lire le clavier
    };
    await stopPrevious(name);
    const execution = await vscode.tasks.executeTask(task);
    running.set(name, execution);
    return execution;
}

// Le fichier demandé, ou celui de l'éditeur, une fois enregistré ; null s'il ne l'est pas.
async function targetOf(uri) {
    let document = vscode.window.activeTextEditor?.document;
    if (uri) document = await vscode.workspace.openTextDocument(typeof uri === "string" ? vscode.Uri.parse(uri) : uri);
    if (!document || !isOurs(document)) return null;
    if (document.isUntitled) {
        const saved = await vscode.workspace.save(document.uri);
        return saved ? vscode.workspace.openTextDocument(saved) : null;
    }
    // Les fichiers importés comptent aussi.
    for (const other of vscode.workspace.textDocuments) {
        if (isOurs(other) && other.isDirty && !other.isUntitled && !(await other.save())) return null;
    }
    return document;
}

function stopPrevious(name) {
    const previous = running.get(name);
    if (!previous) return Promise.resolve();
    return new Promise((resolve) => {
        setTimeout(resolve, 3000);      // s'il vient de finir, l'annonce est déjà passée
        const listener = vscode.tasks.onDidEndTask((e) => {
            if (e.execution !== previous) return;
            listener.dispose();
            resolve();
        });
        previous.terminate();
    });
}

// --- Déboguer ---

async function debug(uri) {
    const document = await targetOf(uri);
    if (!document) return;
    const folder = vscode.workspace.getWorkspaceFolder(document.uri);
    await vscode.debug.startDebugging(folder, {
        type: LANGUAGE, request: "launch", name: `Déboguer ${path.basename(document.uri.fsPath)}`, program: document.uri.fsPath,
    });
}

// Ce que VS Code demande avant de déboguer, avec ou sans launch.json.
const configurations = {
    async resolveDebugConfiguration(folder, config) {
        if (!config.type && !config.request) {          // F5, sans launch.json
            const document = await targetOf();
            if (!document) return undefined;
            Object.assign(config, { type: LANGUAGE, request: "launch", name: "Déboguer ce fichier", program: document.uri.fsPath });
        } else await targetOf();                        // ce qui n'est pas enregistré ne serait pas débogué
        return config;
    },
};

const doors = new Map();        // là où gallop debug et VS Code se rejoignent, par session

// Le programme se lance dans un terminal, dont il garde le clavier et l'affichage. gallop debug et VS Code rejoignent tous les deux le même port de cet
// ordinateur : ce que dit l'un va à l'autre.
const adapters = {
    async createDebugAdapterDescriptor(session) {
        const { program: file, args = [], cwd = null } = session.configuration;
        const program = gallopPath();
        if (!program) throw new Error(NOT_FOUND);
        if (!file || !file.endsWith(".gp")) throw new Error(`« ${file || ""} » n'est pas un fichier .gp : ouvre le programme à déboguer.`);
        const door = net.createServer();
        doors.set(session.id, door);
        await new Promise((resolve, reject) => { door.once("error", reject); door.listen(0, "127.0.0.1", resolve); });
        const { port } = door.address();
        let tracer = null;
        door.once("connection", (socket) => { tracer = socket.setNoDelay(true); });
        const execution = await launch(program, "debug", file, ["--editor", String(port)], args.map(String), cwd);
        while (!tracer) {
            if (![...running.values()].includes(execution)) {
                forget(session);
                throw new Error("Le programme ne se lance pas : le terminal dit pourquoi.");
            }
            await new Promise((resolve) => setTimeout(resolve, 20));
        }
        door.once("connection", (editor) => {
            forget(session);
            pipeline(editor.setNoDelay(true), tracer, editor, () => {});      // quand l'un s'en va, l'autre aussi
        });
        return new vscode.DebugAdapterServer(port, "127.0.0.1");
    },
};

function forget(session) {
    doors.get(session.id)?.close();
    doors.delete(session.id);
}

// --- Activation ---

let session = null;

function activate(context) {
    const diagnostics = vscode.languages.createDiagnosticCollection(LANGUAGE);
    const log = vscode.window.createOutputChannel("Gallop");
    session = new Session(diagnostics, log);
    const current = session;
    const watcher = vscode.workspace.createFileSystemWatcher("**/{*.gp,gallop.toml,gallop.lock}");
    const selector = SCHEMES.map((scheme) => ({ language: LANGUAGE, scheme }));

    context.subscriptions.push(
        diagnostics, log, watcher, current.lensesChanged, current.typesChanged,
        vscode.workspace.onDidOpenTextDocument((d) => current.open(d)),
        vscode.workspace.onDidChangeTextDocument((e) => { if (e.contentChanges.length > 0) current.change(e.document); }),
        vscode.workspace.onDidSaveTextDocument((d) => current.save(d)),
        vscode.workspace.onDidCloseTextDocument((d) => current.close(d)),
        watcher.onDidCreate((uri) => current.fileChanged(uri, 1)),
        watcher.onDidChange((uri) => current.fileChanged(uri, 2)),
        watcher.onDidDelete((uri) => current.fileChanged(uri, 3)),
        vscode.workspace.onDidChangeWorkspaceFolders((e) => current.foldersChanged(e)),
        vscode.workspace.onWillRenameFiles((e) => e.waitUntil(current.moved(e.files))),
        vscode.workspace.onDidChangeConfiguration((e) => {
            if (e.affectsConfiguration("gallop.path")) current.restart();
            if (e.affectsConfiguration("gallop.showTypes")) current.typesChanged.fire();
        }),
        vscode.tasks.onDidEndTask((e) => {
            for (const [name, execution] of running) if (execution === e.execution) running.delete(name);
        }),

        vscode.commands.registerCommand("gallop.run", (uri) => execute("run", uri)),
        vscode.commands.registerCommand("gallop.debug", (uri) => debug(uri)),
        vscode.debug.registerDebugConfigurationProvider(LANGUAGE, configurations),
        vscode.debug.registerDebugAdapterDescriptorFactory(LANGUAGE, adapters),
        vscode.debug.onDidTerminateDebugSession(forget),
        vscode.commands.registerCommand("gallop.test", (uri) => execute("test", uri)),
        vscode.commands.registerCommand("gallop.restart", () => current.restart()),

        vscode.languages.registerHoverProvider(selector, {
            async provideHover(document, position) {
                const found = await current.ask("hover", document, position);
                if (!found) return null;
                return new vscode.Hover(new vscode.MarkdownString(found.contents.value), found.range && toRange(found.range));
            },
        }),
        vscode.languages.registerDefinitionProvider(selector, {
            async provideDefinition(document, position) {
                const found = await current.ask("definition", document, position);
                return found && toLocation(found);
            },
        }),
        vscode.languages.registerReferenceProvider(selector, {
            async provideReferences(document, position, context) {
                const found = await current.ask("references", document, position, {
                    context: { includeDeclaration: context.includeDeclaration },
                });
                return (found || []).map(toLocation);
            },
        }),
        vscode.languages.registerDocumentHighlightProvider(selector, {
            async provideDocumentHighlights(document, position) {
                const found = (await current.ask("documentHighlight", document, position)) || [];
                return found.map((h) => new vscode.DocumentHighlight(toRange(h.range)));
            },
        }),
        // VS Code montre l'erreur près du nom quand il ne peut pas changer.
        vscode.languages.registerRenameProvider(selector, {
            async prepareRename(document, position) {
                const found = await current.demand("prepareRename", document, position);
                if (!found) throw new Error("L'assistance de Gallop n'est pas lancée.");
                return { range: toRange(found.range), placeholder: found.placeholder };
            },
            async provideRenameEdits(document, position, newName) {
                const edit = await current.demand("rename", document, position, { newName });
                return edit && toWorkspaceEdit(edit);
            },
        }),
        vscode.languages.registerCodeActionsProvider(selector, {
            async provideCodeActions(document, range, context) {
                const shown = context.diagnostics.filter((d) => d.source === LANGUAGE);
                if (shown.length === 0) return [];
                const found = await current.ask("codeAction", document, null, {
                    range: { start: range.start, end: range.end }, context: { diagnostics: [] },
                });
                return (found || []).map((a) => toAction(a, shown));
            },
        }, { providedCodeActionKinds: [vscode.CodeActionKind.QuickFix] }),
        vscode.languages.registerSignatureHelpProvider(selector, {
            async provideSignatureHelp(document, position, token, context) {
                const found = await current.ask("signatureHelp", document, position);
                return found && toHelp(found, context.activeSignatureHelp);
            },
        }, "(", ","),
        vscode.languages.registerInlayHintsProvider(selector, {
            onDidChangeInlayHints: current.typesChanged.event,
            async provideInlayHints(document, range) {
                if (!showsTypes(document)) return [];
                const found = await current.ask("inlayHint", document, null, { range: { start: range.start, end: range.end } });
                return (found || []).map(toHint);
            },
        }),
        vscode.languages.registerWorkspaceSymbolProvider({
            async provideWorkspaceSymbols(query) {
                const found = (await current.askAll("symbol", { query })) || [];
                return found.map((s) => new vscode.SymbolInformation(s.name, s.kind - 1, s.containerName, toLocation(s.location)));
            },
        }),
        vscode.languages.registerDocumentSymbolProvider(selector, {
            async provideDocumentSymbols(document) {
                return ((await current.ask("documentSymbol", document)) || []).map(toSymbol);
            },
        }),
        vscode.languages.registerCompletionItemProvider(selector, {
            async provideCompletionItems(document, position) {
                return ((await current.ask("completion", document, position)) || []).map(toItem);
            },
        }, "."),
        vscode.languages.registerCodeLensProvider(selector, {
            onDidChangeCodeLenses: current.lensesChanged.event,
            async provideCodeLenses(document) {
                const found = (await current.ask("codeLens", document)) || [];
                return found.map((l) => new vscode.CodeLens(toRange(l.range), l.command));
            },
        }));

    // Dans un dossier auquel on ne fait pas confiance, rien n'est lancé : il reste les couleurs.
    if (vscode.workspace.isTrusted) current.start();
    else context.subscriptions.push(vscode.workspace.onDidGrantWorkspaceTrust(() => current.start()));
}

function deactivate() {
    session?.stop();
    session = null;
    for (const id of [...doors.keys()]) forget({ id });
}

module.exports = { activate, deactivate };
