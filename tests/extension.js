// L'extension VS Code, devant un faux VS Code : chaque réponse du serveur doit devenir ce que VS Code attend.
// Usage : node extension.js GALLOP DOSSIER_VIDE (lancé par editeur.py)
"use strict";
const assert = require("assert");
const fs = require("fs");
const { spawn } = require("child_process");
const Module = require("module");
const net = require("net");
const path = require("path");
const { pathToFileURL, fileURLToPath } = require("url");

const [gallop, folder] = process.argv.slice(2);

// --- Le faux VS Code -----------------------------------------------------------------

class Position {
    constructor(line, character) {
        assert(Number.isInteger(line) && Number.isInteger(character) && line >= 0 && character >= 0);
        Object.assign(this, { line, character });
    }
}
class Range {
    constructor(start, end) {
        assert(start instanceof Position && end instanceof Position);
        Object.assign(this, { start, end });
    }
}
class Uri {
    constructor(text) { this.text = text; }
    static parse(text) { assert.match(text, /^\w+:/); return new Uri(text); }
    static file(file) { return new Uri(pathToFileURL(file).href); }
    get scheme() { return this.text.split(":")[0]; }
    get fsPath() { return fileURLToPath(this.text); }
    toString() { return this.text; }
}
class Location { constructor(uri, range) { assert(uri instanceof Uri && range instanceof Range); Object.assign(this, { uri, range }); } }
class TextEdit { constructor(range, newText) { assert(range instanceof Range && typeof newText === "string"); Object.assign(this, { range, newText }); } }
class WorkspaceEdit {
    constructor() { this.files = new Map(); }
    set(uri, edits) { assert(uri instanceof Uri && edits.every((e) => e instanceof TextEdit)); this.files.set(uri.toString(), edits); }
}
class MarkdownString { constructor(value) { assert(typeof value === "string"); this.value = value; } }
class Emitter {
    constructor() { this.calls = 0; this.event = () => ({ dispose() {} }); }
    fire() { this.calls++; }
    dispose() {}
}
const simple = (...names) => class { constructor(...values) { names.forEach((n, i) => { this[n] = values[i]; }); } };
const listeners = {};       // ce que l'extension écoute
const providers = {};       // ce qu'elle sait donner
const commands = {};        // ce que l'on peut lui demander
const started = [];         // les programmes qu'elle lance dans un terminal
const settings = { path: gallop, showTypes: true };
const listen = (name) => (action) => { listeners[name] = action; return { dispose() {} }; };
const register = (name) => (...values) => { providers[name] = values.find((v) => Object.values(v).some((f) => typeof f === "function")); return { dispose() {} }; };
const shown = new Map();
const documents = [];

let debugged = null;        // ce qu'elle demande à VS Code de déboguer

const vscode = {
    Position, Range, Uri, Location, TextEdit, WorkspaceEdit, MarkdownString, EventEmitter: Emitter,
    Hover: simple("contents", "range"), Diagnostic: simple("range", "message", "severity"),
    DiagnosticRelatedInformation: simple("location", "message"), CompletionItem: simple("label", "kind"),
    DocumentSymbol: simple("name", "detail", "kind", "range", "selectionRange"), SnippetString: simple("value"),
    CodeLens: simple("range", "command"), DocumentHighlight: simple("range"), CodeAction: simple("title", "kind"),
    CodeActionKind: { QuickFix: "quickfix" }, SignatureHelp: simple(), SignatureInformation: simple("label", "documentation"),
    ParameterInformation: simple("label"), InlayHint: simple("position", "label", "kind"), InlayHintKind: { Type: 1 },
    SymbolInformation: simple("name", "kind", "containerName", "location"),
    window: {
        createOutputChannel: () => ({ appendLine() {}, dispose() {} }), showErrorMessage: (text) => { throw new Error(text); },
        get activeTextEditor() { return { document: documents[0] }; },
    },
    commands: { registerCommand: (name, action) => { commands[name] = action; return { dispose() {} }; } },
    Task: simple("definition", "scope", "name", "source", "execution"), ProcessExecution: simple("process", "args", "options"),
    TaskScope: { Global: 1 }, TaskRevealKind: { Always: 1 }, TaskPanelKind: { Dedicated: 2 },
    tasks: {
        onDidEndTask: listen("taskEnd"),
        async executeTask(task) {
            const { process: program, args, options } = task.execution;
            const execution = { task, text: "", terminate() { child.kill(); } };
            const child = spawn(program, args, { ...options, stdio: ["ignore", "pipe", "pipe"] });
            for (const stream of [child.stdout, child.stderr]) stream.on("data", (data) => { execution.text += data; });
            child.on("close", (code) => { execution.code = code; listeners.taskEnd({ execution }); });
            started.push(execution);
            return execution;
        },
    },
    debug: {
        registerDebugConfigurationProvider: register("configurations"), registerDebugAdapterDescriptorFactory: register("adapters"),
        onDidTerminateDebugSession: listen("debugEnd"),
        startDebugging: async (place, configuration) => { debugged = configuration; return true; },
    },
    DebugAdapterServer: simple("port", "host"),
    workspace: {
        isTrusted: true, textDocuments: documents, getWorkspaceFolder: () => null,
        openTextDocument: async (uri) => documents.find((d) => d.uri.toString() === uri.toString()),
        workspaceFolders: [{ uri: Uri.file(folder), name: "essai" }],
        getConfiguration: () => ({ get: (name, other) => settings[name] ?? other }),
        createFileSystemWatcher: () => ({ onDidCreate: listen("created"), onDidChange: listen("saved"), onDidDelete: listen("deleted"), dispose() {} }),
        onDidOpenTextDocument: listen("open"), onDidChangeTextDocument: listen("change"), onDidSaveTextDocument: listen("save"),
        onDidCloseTextDocument: listen("close"), onDidChangeConfiguration: listen("settings"),
        onDidChangeWorkspaceFolders: listen("folders"), onWillRenameFiles: listen("rename"),
    },
    languages: {
        createDiagnosticCollection: () => ({ set: (uri, list) => shown.set(uri.toString(), list), clear() { shown.clear(); }, dispose() {} }),
        registerHoverProvider: register("hover"), registerDefinitionProvider: register("definition"),
        registerReferenceProvider: register("references"), registerDocumentHighlightProvider: register("highlights"),
        registerRenameProvider: register("rename"), registerCodeActionsProvider: register("actions"),
        registerSignatureHelpProvider: register("signatures"), registerInlayHintsProvider: register("hints"),
        registerWorkspaceSymbolProvider: register("search"), registerDocumentSymbolProvider: register("symbols"),
        registerCompletionItemProvider: register("completion"), registerCodeLensProvider: register("lenses"),
    },
};
const load = Module._load;
Module._load = (name, ...others) => (name === "vscode" ? vscode : load(name, ...others));
const extension = require("../editors/vscode/extension.js");

// --- Le projet ------------------------------------------------------------------------

function open(name, text) {
    const file = path.join(folder, name);
    fs.mkdirSync(path.dirname(file), { recursive: true });
    fs.writeFileSync(file, text);
    const document = { uri: Uri.file(file), languageId: "gallop", version: 1, text, getText() { return this.text; } };
    documents.push(document);
    return document;
}

function change(document, text) {
    document.text = text;
    document.version++;
    listeners.change({ document, contentChanges: [{}] });
}

function at(document, words, shift = 0) {
    const before = document.text.slice(0, document.text.indexOf(words) + shift).split("\n");
    assert(document.text.includes(words), words);
    return new Position(before.length - 1, before[before.length - 1].length);
}

async function until(test) {
    for (let i = 0; i < 400; i++) {
        if (test()) return;
        await new Promise((resolve) => setTimeout(resolve, 25));
    }
    throw new Error(`rien après 10 s : ${test}`);
}

const everywhere = new Range(new Position(0, 0), new Position(999, 0));
const texts = (edit) => [...edit.files].map(([uri, edits]) => [path.basename(uri), edits.map((e) => e.newText)]);

async function run() {
    const plan = open("plan.gp", "// Un point.\nstruct Point { x: int; }\nmethod(int) double_de(n: int) { return 2 * n; }\n");
    const main = open("main.gp", "import plan;\n\nmethod main() {\n    let d = double_de(3);\n    println(plan.double_de(d));\n}\n");
    const context = { subscriptions: [] };
    extension.activate(context);
    const mainUri = main.uri.toString();
    await until(() => shown.has(mainUri));
    assert.deepStrictEqual(shown.get(mainUri), []);

    const hover = await providers.hover.provideHover(main, at(main, "double_de(3)"));
    assert(hover.contents.value.includes("method(int) double_de(n: int)"));
    const uses = await providers.references.provideReferences(main, at(main, "double_de(3)"), { includeDeclaration: true });
    assert.strictEqual(uses.length, 3);
    assert(uses.every((u) => u instanceof Location));
    assert.strictEqual((await providers.references.provideReferences(main, at(main, "double_de(3)"), { includeDeclaration: false })).length, 2);
    assert.strictEqual((await providers.highlights.provideDocumentHighlights(main, at(main, "double_de(3)"))).length, 2);

    // Renommer un nom, puis un fichier.
    const ready = await providers.rename.prepareRename(main, at(main, "double_de(3)", 2));
    assert.strictEqual(ready.placeholder, "double_de");
    const edit = await providers.rename.provideRenameEdits(main, at(main, "double_de(3)"), "deuxFois");
    assert.deepStrictEqual(texts(edit).sort(), [["main.gp", ["deuxFois", "deuxFois"]], ["plan.gp", ["deuxFois"]]]);
    await assert.rejects(providers.rename.prepareRename(main, at(main, "println")), /fait partie de Gallop/);
    await assert.rejects(providers.rename.provideRenameEdits(main, at(main, "double_de(3)"), "for"), /est un mot de Gallop/);
    let moved = null;
    listeners.rename({ files: [{ oldUri: plan.uri, newUri: Uri.file(path.join(folder, "outils/carte.gp")) }], waitUntil: (p) => { moved = p; } });
    assert.deepStrictEqual(texts(await moved), [["main.gp", ["outils.carte", "carte"]]]);

    // Les types dans le code, les paramètres, la recherche.
    const hints = await providers.hints.provideInlayHints(main, everywhere);
    assert.deepStrictEqual(hints.map((h) => [h.label, h.textEdits[0].newText]), [[": int", ": int"]]);
    settings.showTypes = false;
    assert.deepStrictEqual(await providers.hints.provideInlayHints(main, everywhere), []);
    settings.showTypes = true;
    listeners.settings({ affectsConfiguration: (name) => name === "gallop.showTypes" });
    const help = await providers.signatures.provideSignatureHelp(main, at(main, "double_de(3)", 10), null, {});
    assert.strictEqual(help.signatures[0].label, "method(int) double_de(n: int)");
    assert.deepStrictEqual([help.activeSignature, help.activeParameter, help.signatures[0].parameters[0].label], [0, 0, [22, 28]]);
    const found = await providers.search.provideWorkspaceSymbols("poi");
    assert.deepStrictEqual(found.map((s) => [s.name, s.containerName]), [["Point", "plan.gp"]]);

    // Un import oublié : l'ampoule, puis la complétion, l'écrivent.
    change(main, "method main() {\n    let p = Point { x: 1 };\n}\n");
    await until(() => (shown.get(mainUri) || []).length === 1);
    const errors = shown.get(mainUri).map((d) => Object.assign(d, { source: "gallop" }));
    const [action] = await providers.actions.provideCodeActions(main, errors[0].range, { diagnostics: errors });
    assert.strictEqual(action.title, "Ajouter « import plan; »");
    assert(action.isPreferred && action.diagnostics.length === 1);
    assert.deepStrictEqual(texts(action.edit), [["main.gp", ["import plan;\n\n"]]]);
    assert.deepStrictEqual(await providers.actions.provideCodeActions(main, errors[0].range, { diagnostics: [] }), []);
    change(main, "method main() {\n    let p = double\n}\n");
    const items = await providers.completion.provideCompletionItems(main, at(main, "double", 6));
    const item = items.find((i) => i.label.label === "double_de");
    assert.strictEqual(item.label.description, "import plan");
    assert.strictEqual(item.additionalTextEdits[0].newText, "import plan;\n\n");
    assert.strictEqual(item.command.command, "editor.action.triggerParameterHints");

    assert.strictEqual((await providers.lenses.provideCodeLenses(main)).length, 2);
    assert.strictEqual((await providers.symbols.provideDocumentSymbols(plan)).length, 2);
    listeners.folders({ added: [], removed: vscode.workspace.workspaceFolders });
    assert.strictEqual((await providers.search.provideWorkspaceSymbols("poi")).length, 1);      // le dossier des fichiers ouverts
    listeners.close(main);
    await debug();
    extension.deactivate();
    console.log("ok");
}

// Le débogueur : ce que l'extension demande, puis le dialogue avec le vrai « gallop debug ».
async function debug() {
    const file = open("pas.gp", "method main(args: string[]) {\n    let n = args.length;\n    println(n);\n}\n");
    await commands["gallop.debug"](file.uri.toString());
    assert.deepStrictEqual([debugged.type, debugged.request, debugged.program], ["gallop", "launch", file.uri.fsPath]);
    documents.unshift(documents.pop());
    const empty = await providers.configurations.resolveDebugConfiguration(undefined, {});
    assert.deepStrictEqual([empty.type, empty.program], ["gallop", file.uri.fsPath]);

    const session = { id: "un", configuration: { program: file.uri.fsPath, args: ["a", "b c"], cwd: folder } };
    const server = await providers.adapters.createDebugAdapterDescriptor(session);
    const socket = net.connect(server.port, server.host);
    let heard = "";
    socket.on("data", (data) => { heard += data; });
    const say = (command, values) => {
        const text = JSON.stringify({ seq: 1, type: "request", command, arguments: values });
        socket.write(`Content-Length: ${Buffer.byteLength(text)}\r\n\r\n${text}`);
    };
    say("initialize", {});
    say("launch", {});
    await until(() => heard.includes('"initialized"'));
    say("setBreakpoints", { source: { path: file.uri.fsPath }, breakpoints: [{ line: 3 }] });
    say("configurationDone", {});
    await until(() => heard.includes('"stopped"'));
    say("stackTrace", { threadId: 1 });
    say("evaluate", { frameId: 1, expression: "args" });
    say("continue", { threadId: 1 });
    await until(() => started[0].code !== undefined);
    assert(heard.includes('[\\"a\\", \\"b c\\"]') && heard.includes('"terminated"'), heard);
    assert.deepStrictEqual([started[0].code, started[0].text], [0, "2\n"]);
    listeners.debugEnd(session);
    await new Promise((resolve) => net.connect(server.port, server.host).on("error", resolve).on("connect", () => assert.fail("la porte est restée ouverte")));

    const wrong = open("faux.gp", "method main() { let n: int = true; }\n");
    await assert.rejects(providers.adapters.createDebugAdapterDescriptor({ id: "deux", configuration: { program: wrong.uri.fsPath } }), /le terminal dit pourquoi/);
    assert(started[1].text.includes("« bool »"), started[1].text);
    await assert.rejects(providers.adapters.createDebugAdapterDescriptor({ id: "trois", configuration: { program: "notes.txt" } }), /n'est pas un fichier/);
}

run().then(() => process.exit(0), (error) => { console.error(error); process.exit(1); });
