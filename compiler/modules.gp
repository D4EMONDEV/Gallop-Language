// Les fichiers d'un programme : celui donné à gallop, et tous ceux qu'il importe.
import ast;
import builtins;
import externs;
import lexer;
import engine;
import engine_linux;
import engine_linux_arm64;
import engine_linux_x64;
import engine_network;
import engine_network_linux;
import engine_network_windows;
import engine_graphics;
import engine_graphics_linux;
import engine_graphics_windows;
import engine_windows;
import graphics;
import json_text;
import secrets;
import library;
import network;
import parser;
import project;
import ranges;
import server;
import shared;
import source;
import system;
import target;
import tasks;
import token;

class Module {
    let rank: int;              // sa place dans la liste des fichiers
    let home: Package;          // le projet ou le paquet dont il fait partie
    let name: string;           // outils.texte, à partir du dossier de celui-ci
    let file: string;           // outils/texte.gp, à partir du dossier d'où partent les imports du programme
    let source: Source;
    var tree: Program = Program { };
    let imports: int?[] = [];   // pour chaque import, le rang du fichier ; null s'il est introuvable
    let given: int[][] = [];    // et celui de tous les fichiers qu'il donne : un paquet peut en montrer plusieurs
    let shows: int[] = [];      // ceux que celui-ci donne à qui l'importe : il porte le nom de son paquet
    let isLibrary: bool = false;    // ce que le langage fournit, et que tous les fichiers voient

    method(bool) sees(rank: int) { return given.any(list => list.contains(rank)); }

    // Ceux dont il a besoin : ce qu'il importe, et ce qu'il montre.
    method(int[]) leadsTo() {
        let list = shows.copy();
        for (let rank in imports) { if (rank != null) { list.push(rank); } }
        return list;
    }
}

class Loader {
    let project: Project;       // son dossier est celui d'où partent les imports
    let rootName: string;       // le fichier principal, à partir de là
    let report: Report;         // commun à tous les fichiers
    let openFiles: string[string];  // le texte des fichiers qu'un éditeur est en train de modifier, par leur chemin
    let modules: Module[] = [];
    var needsLibrary: bool = false;
    var needsEngine: bool = false;      // pour en faire un exécutable : le moteur fait aussi partie du programme
    var target: Target = Target.Linux;  // la machine à laquelle le programme est destiné
    let besides: string[] = [];         // les DLL trouvées à côté du programme, ou dans ses paquets
    let providedNames: string[] = [];   // ceux des autres fichiers de runtime/ que le programme écrit
    let isTolerant: bool;       // pour un éditeur : lit aussi l'arbre d'un fichier mal découpé, sans rien signaler de plus

    // Le dossier de `project` contient le fichier principal, directement ou non.
    constructor(main: Source, project: Project, openFiles: string[string], isTolerant: bool) {
        rootName = main.path.substring(project.folder.length);
        this.project = project;
        this.openFiles = openFiles;
        this.isTolerant = isTolerant;
        report = main.report;
        add(project.root(), main);
    }

    method add(home: Package, source: Source) {
        let path = source.path;
        let file = path.substring(home.folder.length);
        let shown = if (path.startsWith(project.folder)) path.substring(project.folder.length) else path;
        let name = file.substring(0, file.length - 3).split('/').join("."); // sans .gp
        modules.push(Module { rank: modules.length, home: home, name: name, file: shown, source: source });
    }

    // Un autre fichier du projet, que le fichier principal n'importe peut-être pas.
    method include(path: string) {
        if (modules.any(m => m.source.path == path)) { return; }
        let text = openFiles[path] ?? readFile(path);
        if (text != null) { add(project.root(), Source { path: path, text: text, report: report }); }
    }

    method(Module[]) run() {
        for (var i = 0; i < modules.length; i++) { // la liste s'allonge au fil des imports
            let m = modules[i];
            let errorsBefore = report.found;
            let tokens = Lexer(m.source).run();
            let isBroken = report.found > errorsBefore;
            if (isBroken && !isTolerant) { continue; }
            if (usesLibrary(tokens)) { needsLibrary = true; }
            providedNames.pushAll(provided(tokens));
            let source = if (isBroken) Source { path: m.source.path, text: m.source.text } else m.source;
            m.tree = Parser { source: source, tokens: tokens, program: m.tree }.run();
            for (let name in m.tree.imports) { m.imports.push(find(m, name)); }
            findShown(m);
            for (let e in m.tree.externs) { locate(m, e); }
        }
        for (let m in modules) { for (let rank in m.imports) { m.given.push(if (rank != null) givenBy(rank) else []); } }
        let used = providedNames.filter(name => !modules.any(m => declares(m.tree, name)));
        let usesNetwork = used.any(isNetwork);
        let usesGraphics = used.any(isGraphics);
        let isServer = used.contains("serve");      // un serveur web s'occupe de plusieurs visiteurs à la fois
        let usesTasks = isServer || used.any(isTasks);
        // Une méthode du programme peut s'appeler random ou pushAll, et recevoir elle aussi une suite.
        let usesRanges = modules.any(m => m.tree.ranges > 0 || m.tree.methods.any(f => takesRange(f.name.text)) || m.tree.types.any(t => t.methods.any(f => takesRange(f.name.text))));
        let text = (if (needsLibrary) libraryText() else "") + (if (usesRanges) rangesText() else "") + (if (usesNetwork) networkText() else "")
            + (if (usesTasks) tasksText() else if (usesNetwork) "private method stopHere() { }\n" else "")
            + (if (isServer) serverText() else "") + (if (usesGraphics) graphicsText() else "")
            + (if (used.any(isJson)) jsonText() else "") + (if (used.any(isSecrets)) secretsText() else "") + (if (needsEngine) engineText() + systemText() else "")
            + (if (needsEngine && usesNetwork) engineNetworkText() + (if (target is Windows) engineNetworkWindowsText() else engineNetworkLinuxText()) else "") + (if (needsEngine && usesGraphics) engineGraphicsText() + (if (target is Windows) engineGraphicsWindowsText() else engineGraphicsLinuxText()) else "");
        if (text != "") { addLibrary(text); }
        return modules;
    }

    // Les fichiers que le gallop.toml d'un paquet montre à qui importe celui qui porte son nom.
    private method findShown(m: Module) {
        let source = m.home.source ?? return;
        if (m.source.path != m.home.folder + m.home.entryFile()) { return; }
        for (let s in m.home.shows) {
            let name = Name { text: s.name, span: s.span };
            let place = placeOf(m, source, name) ?? continue;
            let rank = open(m, source, place, name) ?? continue;
            if (rank != m.rank && !m.shows.contains(rank)) { m.shows.push(rank); }
        }
    }

    private method(int[]) givenBy(rank: int) {
        let list = [rank];
        for (var i = 0; i < list.length; i++) { for (let r in modules[list[i]].shows) { if (!list.contains(r)) { list.push(r); } } }
        return list;
    }

    // La moitié du moteur qui parle au système, avec les numéros que lui donne ce processeur.
    private method(string) systemText() {
        return match (target) {
            Windows => engineWindowsText();
            Linux => engineLinuxText() + engineLinuxX64Text();
            LinuxArm => engineLinuxText() + engineLinuxArm64Text();
        };
    }

    // Un fichier C est d'abord cherché à côté de celui qui l'annonce. Sinon, un « .h » est fourni par le système ; un « .c »,
    // lui, fait partie du programme.
    method locate(m: Module, header: Extern) {
        if (header.isMachine() || header.isFound) { return; }
        if (header.isShared()) {
            if (header.file.text.contains("/")) { return; }      // déjà signalé
            findNames(m, header);
            if (needsEngine && header.nameOn(target is Windows) == null) { refuseSystem(m, header); }
            return;
        }
        if (needsEngine && target is Windows) {
            m.source.error(header.file.span, "Un programme pour Windows ne peut pas se servir d'un fichier C.\nPourquoi : il faudrait un compilateur C pour Windows.\n"
                + "Solution : fais-en d'abord une bibliothèque, et nomme-la : « extern \"${plainName(header.file.text.split('/').last())}.dll\" ».");
            return;
        }
        let path = folderOf(m.source.path) + header.file.text;
        if (fileExists(path)) { header.path = shortPath(path); }
        else if (path.endsWith(".c")) { m.source.error(header.file.span, readProblem(path)); }
    }

    // Les noms que contient cette bibliothèque, lus dans celle de cet ordinateur : la DLL est à côté du programme, dans un de ses paquets ou dans
    // Windows, et l'autre là où Linux la cherchera. Celle de l'autre système sert à défaut de la bonne.
    private method findNames(m: Module, header: Extern) {
        let dll = header.nameOn(true);
        let shared = header.nameOn(false);
        let isForWindows = ON_WINDOWS || target is Windows;
        let places = [folderOf(m.source.path), project.folder] + project.packages.map(p => p.folder);
        let beside = if (dll != null) places.map(f => f + dll.text).find(p => fileExists(p)) else null;
        let forWindows = beside ?? (if (dll != null) findDll(dll.text) else null);
        if (beside != null && !besides.contains(beside)) { besides.push(beside); }
        let forLinux = if (shared != null) findShared(shared.text) else null;
        let place = if (isForWindows) forWindows ?? forLinux else forLinux ?? forWindows;
        if (place != null) {
            header.names = exportedBy(place);
            header.read = place.split('/').last();
            header.isOther = isDll(header.read) != isForWindows;
        } else if (m.home.rank == 0 && !isForWindows && shared != null) {
            m.source.warning(shared.span, "« ${shared.text} » n'est pas installée sur cet ordinateur : je ne peux pas vérifier ses noms.");
        }
    }

    // Ce bloc ne nomme la bibliothèque que sous l'autre système.
    private method refuseSystem(m: Module, header: Extern) {
        let name = header.file.text;
        m.source.error(header.file.span, if (target is Windows)
            "« ${name} » est une bibliothèque de Linux, et ce programme est pour Windows.\nSolution : ajoute son nom sous Windows, comme « extern \"${name}\" or \"${dllLike(name)}\" »."
            else "« ${name} » est une bibliothèque de Windows, et ce programme est pour Linux.\nSolution : ajoute son nom sous Linux, comme « extern \"lib${plainName(name)}.so.1\" or \"${name}\" » ; s'il n'est que pour Windows, "
            + "construis-le avec « gallop build --windows ».");
    }

    method addLibrary(text: string) {
        let source = Source { path: "Gallop", text: text, report: report };
        let tree = Parser { source: source, tokens: Lexer(source).run(), isLibrary: true }.run();
        modules.push(Module {
            rank: modules.length, home: Package { folder: "" }, name: "Gallop", file: "Gallop", source: source, tree: tree, isLibrary: true
        });
    }

    // Le rang du fichier importé, chargé si c'est la première fois.
    method(int?) find(from: Module, name: Name) {
        let place = placeOf(from, from.source, name) ?? return null;
        if (place.path == from.source.path) {
            from.source.error(name.span, "Un fichier ne s'importe pas lui-même.\nSolution : retire cette ligne.");
            return null;
        }
        for (let i in 0..<from.imports.length) {
            if (from.tree.imports[i].text == name.text) {
                from.source.add(Severity.Unused, name.span, "« ${name.text} » est déjà importé plus haut.");
                return from.imports[i];
            }
        }
        return open(from, from.source, place, name);
    }

    // `source` : là où ce nom est écrit, ce fichier ou le gallop.toml de son paquet.
    private method(int?) open(from: Module, source: Source, place: ImportPlace, name: Name) {
        let path = place.path;
        for (let i, module in modules) {
            if (module.source.path == path) { return i; }
        }

        let text = openFiles[path] ?? readFile(path);
        let isMisnamed = ON_WINDOWS && text != null && otherCase(place.home.folder, path.substring(place.home.folder.length)) != null;
        if (text != null && !isMisnamed) {
            add(place.home, Source { path: path, text: text, report: report, isSilent: place.home.address != "" });
            return modules.length - 1;
        }
        source.error(name.span, if (text == null && exists(path)) readProblem(path)
            else "Je ne trouve pas le fichier « ${path} ».${suggest(from, place.home, name.text)}");
        return null;
    }

    // Où se trouve ce que désigne cet import : un fichier du même projet, ou celui d'un paquet. null après un message.
    method(ImportPlace?) placeOf(from: Module, source: Source, name: Name) {
        let own = from.home.folder + fileOf(name.text);
        let words = name.text.split('.');
        let need = from.home.need(words[0]) ?? return ImportPlace { home: from.home, path: own };
        if (exists(own)) {
            source.error(name.span, "« ${own} » porte le même nom qu'un paquet de ${PROJECT_FILE}.\nSolution : renomme ce fichier.");
            return null;
        }
        let rank = need.rank ?? return null;       // déjà signalé dans gallop.toml
        let home = project.packages[rank];
        if (home.isMissing) {
            source.error(name.span, "Le paquet « ${need.word} » n'est pas encore téléchargé.\nSolution : lance « gallop packages ».");
            return null;
        }
        return ImportPlace { home: home, path: home.pathOf(words) };
    }

    method(bool) exists(path: string) { return openFiles.contains(path) || fileExists(path); }

    // Fin de message pour un fichier introuvable, quand on devine ce qui était voulu.
    method(string) suggest(from: Module, home: Package, name: string) {
        if (let real = otherCase(home.folder, fileOf(name))) { return caseHint(real, if (home == from.home) "import ${real.replaceFirst(".gp", "").replace("/", ".")};" else null); }
        if (home != from.home) {
            if (name.contains(".")) { return ""; }
            let files = (listFolder(home.folder) ?? []).filter(f => f.endsWith(".gp")).map(f => f.substring(0, f.length - 3));
            return if (files.length == 0) "\nPourquoi : ce paquet ne contient aucun fichier .gp."
                else "\nSolution : importe l'un des fichiers de ce paquet, « import ${name}.${files[0]}; ».";
        }
        if (CHAPTERS.contains(name)) { return "\nPourquoi : « ${name} » fait déjà partie de Gallop.\nSolution : retire cette ligne, il n'y a rien à importer."; }
        if (name.length > 3 && name.endsWith(".gp")) {
            return "\nSolution : écris « import ${name.substring(0, name.length - 3)}; », sans « .gp ».";
        }
        let isProject = home.source != null;
        if (!isProject && exists("${home.folder}../${fileOf(name)}")) {
            return "\nPourquoi : les imports partent du dossier de ${rootName}.\nSolution : donne plutôt à gallop le fichier principal "
                + "du programme.";
        }
        let parts = from.name.split('.');
        parts.pop();
        parts.push(name);
        let near = parts.join(".");
        if (exists(home.folder + fileOf(near))) {
            return "\nPourquoi : les imports partent du dossier de ${if (isProject) PROJECT_FILE else rootName}.\nSolution : écris « import ${near}; ».";
        }
        if (!isProject || home != project.root()) { return ""; }
        if (!name.contains(".")) { return "\nSolution : si c'est un paquet, ajoute-le avec « gallop add ${name} »."; }
        let first = name.split('.')[0];
        return if (folderExists(home.folder + first)) "" else "\nSolution : si « ${first} » est un paquet, ajoute-le avec « gallop add ${first} ».";
    }
}

struct ImportPlace {
    home: Package;
    path: string;
}

// Ce qui s'écrit après « import » dans ce fichier pour obtenir l'autre ; null s'il est dans un paquet que rien ici ne demande.
method(string?) importName(here: Module, other: Module) {
    if (here.home != other.home) {
        for (let n in here.home.needs) { if (let p = n.home) { if (p.given().contains(other.source.path)) { return n.word; } } }
    }
    return ownName(here, other);
}

// De même, mais pour ce fichier seulement, et non pour tout ce que montre son paquet.
method(string?) ownName(here: Module, other: Module) {
    if (here.home == other.home) { return other.name; }
    let need = here.home.needs.find(n => n.rank != null && n.rank! == other.home.rank) ?? return null;
    return if (other.name + ".gp" == other.home.entryFile()) need.word else "${need.word}.${other.name}";
}

// Les types de runtime/library.gp, et les méthodes intégrées qui s'en servent.
private method(bool) usesLibrary(tokens: Token[]) {
    for (let i, t in tokens) {
        if (t.kind != Kind.Name) { continue; }
        match (t.text) {
            "DateTime", "now", "toDate", "fileDate", "setFileDate" => return true;
            "date" => { if (tokens[i + 1].kind == Kind.LeftParen) { return true; } } // souvent le nom d'une variable
            else => {}
        }
    }
    return false;
}

// Les noms de runtime/network.gp et de runtime/server.gp, puis ceux de runtime/graphics.gp, de runtime/tasks.gp et de
// runtime/json.gp, qu'un programme peut écrire.
private let NETWORK: string[16] = [
    "httpGet", "httpPost", "httpRequest", "download", "serve", "Request", "Response", "NetworkError", "urlEncode",
    "connect", "listen", "Connection", "Server", "openUdp", "UdpSocket", "UdpMessage"
];

private let GRAPHICS: string[11] = [
    "Window", "Canvas", "Image", "loadImage", "Color", "rgb", "Key", "MouseButton", "Sound", "loadSound", "MediaError"
];

private let TASKS: string[6] = ["start", "Task", "TaskCancelled", "Channel", "isCancelled", "parallelMap"];

private let JSON: string[5] = ["fromJson", "parseJson", "toJson", "Json", "JsonError"];

// Ceux de runtime/secrets.gp.
private let SECRETS: string[2] = ["sha256", "randomKey"];

private method(bool) isNetwork(name: string) { return NETWORK.contains(name); }
private method(bool) isGraphics(name: string) { return GRAPHICS.contains(name); }
private method(bool) isTasks(name: string) { return TASKS.contains(name); }
private method(bool) isJson(name: string) { return JSON.contains(name); }
private method(bool) isSecrets(name: string) { return SECRETS.contains(name); }
private method(bool) isProvided(name: string) { return isNetwork(name) || isGraphics(name) || isTasks(name) || isJson(name) || isSecrets(name); }

// Ceux qu'il écrit, sauf après un point ou pour nommer une variable, un champ ou le cas d'un enum : « connect », « Image » ou « Key »
// sont des mots courants. Dans une classe qui a une méthode « start », start() est aussi la sienne ; avec quelque chose à lancer, c'est peut-être celle
// de Gallop : voir isProvided, dans calls.gp.
private method(string[]) provided(tokens: Token[]) {
    let found: string[] = [];
    var inCases = false;        // dans la liste des cas d'un enum
    var depth = 0;
    var isType = false;         // la prochaine accolade ouvre un type
    var own: string[] = [];     // les méthodes du type où l'on est
    for (let i, t in tokens) {
        match (t.kind) {
            Class, Struct, Enum, Interface => { isType = depth == 0; }
            LeftBrace => {
                if (i > 1 && tokens[i - 2].kind == Kind.Enum) { inCases = true; }
                if (isType) { own = methodsIn(tokens, i); }
                isType = false;
                depth++;
            }
            RightBrace => {
                inCases = false;
                depth--;
                if (depth == 0 && own.length > 0) { own = []; }
            }
            Method => { inCases = false; }
            else => {}
        }
        if (t.kind != Kind.Name || !isProvided(t.text) || found.contains(t.text)) { continue; }
        if (own.contains(t.text)) {
            if (t.text != "start" || tokens[i + 1].kind != Kind.LeftParen || tokens[i - 1].kind == Kind.RightParen) { continue; }     // method(int) start(...)
            let isTask = tokens[i + 2].kind == Kind.LeftParen && tokens[i + 3].kind == Kind.RightParen;                             // start(() => ...)
            if (!isTask && (!own.contains("start()") || tokens[i + 2].kind == Kind.RightParen)) { continue; }                       // start(travaille)
        }
        if (t.text == "parallelMap") { found.push(t.text); continue; }  // toujours après un point
        if (t.text == "start" && tokens[i + 1].kind != Kind.LeftParen) { continue; }    // souvent le nom d'une variable
        let isOther = i > 0 && match (tokens[i - 1].kind) {
            Dot, QuestionDot, Let, Var, Method => true;
            LeftBrace, Comma => inCases;
            else => false;
        };
        let isNamed = match (tokens[i + 1].kind) { Colon, Arrow => true; else => false; };     // un champ, ou un cas dans un match
        if (!isOther && !isNamed) { found.push(t.text); }
    }
    return found;
}

// Les noms des méthodes du type dont voici l'accolade ouvrante, et en plus « nom() » pour celles qui n'attendent rien.
private method(string[]) methodsIn(tokens: Token[], open: int) {
    let names: string[] = [];
    var depth = 0;
    for (var i = open; i < tokens.length; i++) {
        match (tokens[i].kind) {
            LeftBrace => { depth++; }
            RightBrace => { depth--; if (depth == 0) { break; } }
            Method => {
                if (depth != 1) { continue; }
                i++;
                if (tokens[i].kind == Kind.LeftParen) { // le type qu'elle renvoie
                    var inside = 0;
                    while (i < tokens.length - 1) {
                        if (tokens[i].kind == Kind.LeftParen) { inside++; }
                        if (tokens[i].kind == Kind.RightParen) { inside--; }
                        i++;
                        if (inside == 0) { break; }
                    }
                }
                if (tokens[i].kind != Kind.Name) { continue; }
                names.push(tokens[i].text);
                if (tokens[i + 1].kind == Kind.LeftParen && tokens[i + 2].kind == Kind.RightParen) { names.push(tokens[i].text + "()"); }
            }
            else => {}
        }
    }
    return names;
}

// Ce fichier déclare-t-il lui-même ce nom ? C'est alors le sien que le programme utilise.
private method(bool) declares(tree: Program, name: string) {
    return tree.types.any(t => t.name.text == name) || tree.methods.any(m => m.name.text == name)
        || tree.constants.any(c => c.name.text == name);
}

// Le dossier de ce fichier, avec son « / » final ; vide si c'est le dossier courant.
method(string) folderOf(path: string) {
    return path.substring(0, path.length - path.split('/').pop().length);
}

// outils.texte -> outils/texte.gp
method(string) fileOf(name: string) { return name.split('.').join("/") + ".gp"; }

test "trouve le fichier d'un import" {
    check(fileOf("outils") == "outils.gp");
    check(fileOf("outils.texte") == "outils/texte.gp");
}

test "ne charge la bibliothèque que pour les programmes qui s'en servent" {
    let uses = (text: string) => usesLibrary(Lexer(Source { path: "jeu.gp", text: text }).run());
    check(uses("let t = now();"));
    check(uses("let jour = date(2026, 12, 25);"));
    check(!uses("let date = 3;"));
    check(!uses("println(\"now\"); // now"));
    let network = (text: string) => provided(Lexer(Source { path: "jeu.gp", text: text }).run());
    check(network("let r = httpGet(url); serve(80, r => Response { });") == ["httpGet", "serve", "Response"]);
    check(network("let connect = a.connect(b?.download);") == []);
    check(network("let w = Window(\"x\", 1, 1); w.clear(Color.Red); w.Key;") == ["Window", "Color"]);
    check(network("enum Genre { Image, Key, Sound(rgb: int, c: Color) } struct A { connect: bool; }") == ["Color"]);
    check(network("let n = match (g) { Image => 1; Key => 2; else => 3; };") == []);
    check(network("enum Genre { Key } method f(k: Key, c: Canvas) { g(1, Image); }") == ["Key", "Canvas", "Image"]);
    check(network("enum Genre { Key method(Color) teinte() { return f(1, rgb(1, 2, 3)); } }") == ["Color", "rgb"]);
    check(network("let t = start(() => 1); let c = Channel<int>(); v.parallelMap(f); c.start(2);") == ["start", "Channel", "parallelMap"]);
    check(network("let start = 3; let t: Task<int>[] = []; method start(n: int) { }") == ["Task"]);
    check(network("class A { method f() { start(1); } method((int) => bool) start(n: int) { connect(n); } }") == ["connect"]);
    check(network("class A { method start() { } } method main() { start(() => 1); }") == ["start"]);
    check(network("let j = fromJson<Json>(t); try { } catch (e: JsonError) { } let toJson = a.parseJson();") == ["fromJson", "Json", "JsonError"]);

    // Un nom que déclare le programme est le sien.
    let isAlone = (text: string) => {
        let main = Source { path: "jeu.gp", text: text };
        return Loader(main, plainProject("", main.report), [], false).run().length == 1;
    };
    check(isAlone("method main() { println(1); }"));
    check(!isAlone("method main() { println(toJson(1)); }"));
    check(isAlone("method(string) toJson(n: int) { return \"\"; } method main() { println(toJson(1)); }"));
    check(isAlone("struct Json { a: int; } method main() { println(Json { a: 1 }); }"));
}
