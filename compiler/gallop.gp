// La commande « gallop » : ligne de commande et enchaînement des étapes.
import advice;
import ast;
import bridge;
import c_compiler;
import carried;
import checker;
import commands;
import dap;
import declarations;
import doubts;
import externs;
import frame;
import lexer;
import lsp;
import m_debug;
import m_elf;
import m_program;
import modules;
import parser;
import project;
import registry;
import source;
import system;
import target;
import tokens;
import tree;
import typed;
import types;

private let VERSION = "Gallop 0.3.0";

method(string) usage() {
    let lines = [
        VERSION,
        "",
        "Usage :",
        "  gallop run fichier.gp [arguments]  compile et exécute ; les arguments vont à main(args)",
        "  gallop build fichier.gp [-o nom]   produit un exécutable natif",
        "  gallop test fichier.gp             lance ses tests et ceux des fichiers qu'il importe",
        "  gallop check fichier.gp            vérifie sans compiler",
        "  gallop tokens fichier.gp           affiche le découpage en mots et symboles",
        "  gallop tree fichier.gp             affiche l'arbre syntaxique",
        "  gallop types fichier.gp            affiche le programme avec tous ses types",
        "  gallop lsp                         répond à un éditeur de texte, qui le lance lui-même",
        "  gallop debug                       de même, pour suivre un programme pas à pas",
        "",
        "Projets :",
        "  gallop new mon-jeu                 crée un dossier avec gallop.toml, main.gp et .gitignore",
        "  gallop run [arguments]             sans fichier, ces commandes s'occupent du projet où l'on est :",
        "  gallop build, test, check          son main.gp, ou tous ses fichiers pour « test » et « check »",
        "  gallop search [mot]                montre les paquets du registre, ou ceux qui parlent de ce mot",
        "  gallop add nom [1.2.0]             ajoute un paquet du registre, d'un dépôt git ou d'un dossier",
        "  gallop remove nom                  retire un paquet",
        "  gallop update [nom]                passe aux versions les plus récentes qui conviennent",
        "  gallop packages                    télécharge les paquets qui manquent, et en donne la liste",
        "  gallop login                       garde la clé qui permet de publier dans le registre",
        "  gallop publish 1.2.0               lance les tests, pose l'étiquette git de cette version, et l'envoie au registre",
        "",
        "Options, à placer avant le fichier avec « run » :",
        "  -o NOM         nom de l'exécutable",
        "  --debug        sans optimisation, avec symboles pour gdb",
        "  --windows      avec « build » : un programme pour Windows, nom.exe",
        "  --arm64        avec « build » : un programme pour Linux, sur un processeur ARM64",
        "  --leak-check   signale en fin d'exécution les objets jamais libérés",
        "  --version      affiche la version",
        "  --             ce qui suit va au programme",
        "",
        "Environnement, pour un autre registre que ${registryPlace()} :",
        "  GALLOP_REGISTRY  son adresse",
        "  GALLOP_KEY       la clé pour y publier, au lieu de celle de « gallop login »",
        "",
        "Environnement, si un bloc « extern » nomme un fichier .h ou .c :",
        "  GALLOP_CC      compilateur C à utiliser, au lieu de cc, gcc ou clang",
        "  GALLOP_CFLAGS  options supplémentaires pour ce compilateur",
    ];
    return (if (ON_WINDOWS) lines.filter(l => !NOT_ON_WINDOWS.any(a => l.startsWith(a))) else lines).join("\n").trim();
}
private let NOT_ON_WINDOWS = ["  gallop debug", "  --debug", "  --windows", "  --arm64", "Environnement, si un bloc", "  GALLOP_CC", "  GALLOP_CFLAGS"];

// Ce que demande la ligne de commande.
class CommandLine {
    var command: string = "";
    let words: string[] = [];       // le fichier, le nom d'un paquet...
    let programArgs: string[] = []; // ce qui suit le fichier dans « gallop run »
    var output: string? = null;
    var isDebug: bool = false;
    var isLeakCheck: bool = false;
    var target: Target = host();            // la machine à laquelle le programme est destiné
    private var elsewhere: string? = null;  // l'option qui la choisit
    var editor: string? = null;     // où « gallop debug » attend l'éditeur

    // Le code de fin s'il n'y a rien de plus à faire.
    method(int?) read(args: string[]) {
        var isForProgram = false;   // la suite va au programme,
        var isCut = false;          // et « -- » l'a déjà dit
        for (var i = 0; i < args.length; i++) {
            let a = args[i];
            if (isForProgram) {
                // « gallop run x.gp -- a » donne « a », comme « gallop run -- a ».
                if (a == "--" && !isCut && programArgs.length == 0) { isCut = true; } else { programArgs.push(a); }
                continue;
            }
            if (a is "-h" or "--help" or "help") { println(usage()); return 0; }
            if (a == "--version") { println(VERSION); return 0; }
            if (a == "--debug") { isDebug = true; }
            else if (a == "--leak-check") { isLeakCheck = true; }
            else if (a is "--windows" or "--arm64") {
                if (elsewhere != null && elsewhere != a) { return fail("« --windows » et « --arm64 » ne vont pas ensemble : un programme n'est destiné qu'à une machine."); }
                elsewhere = a;
                target = if (a == "--windows") Target.Windows else Target.LinuxArm;
            }
            else if (a == "--native") { return fail("« --native » ne sert plus : Gallop se passe maintenant toujours du C.\nSolution : retire-le."); }
            else if (a == "-o") {
                i++;
                if (i == args.length || args[i] == "") { return fail("Il manque un nom après « -o »."); }
                output = plainPath(args[i]);
            }
            else if (a == "--editor" && command == "debug") {
                i++;
                if (i == args.length || args[i] == "") { return fail("Il manque une adresse après « --editor »."); }
                editor = args[i];
            }
            else if (a == "--stdio" && command == "lsp") { continue; }  // que beaucoup d'éditeurs ajoutent
            else if (a == "--" && isLaunched(command)) { isForProgram = true; isCut = true; }
            else if (a.startsWith("-")) { return fail("Je ne connais pas l'option « ${a} ».\nSolution : « gallop --help » les montre toutes."); }
            else if (command == "") { command = a; }
            else {
                // Dans un projet, « gallop run zoé » lance main.gp.
                if (isLaunched(command) && !a.endsWith(".gp") && projectAround("") != null) { programArgs.push(a); } else { words.push(plainPath(a)); }
                isForProgram = isLaunched(command);
            }
        }
        return null;
    }
}

private method(bool) isLaunched(command: string) { return command is "run" or "debug"; }

// Le nombre de mots qui suivent cette commande, au plus ; null si elle n'existe pas.
private method(int?) mostWords(command: string) {
    return match (command) {
        "run", "debug", "build", "test", "check", "tokens", "tree", "types", "new", "remove", "update", "publish", "search" => 1;
        "add" => 2;
        "packages", "lsp", "login" => 0;
        else => null;
    };
}

method(int) main(args: string[]) {
    let request = CommandLine { };
    let done = request.read(args);
    if (done != null) { return done; }
    let command = request.command;
    let words = request.words;
    if (command == "") { eprintln(usage()); return 2; }
    let most = mostWords(command);
    if (most == null) { return fail("Je ne connais pas la commande « ${command} ».\nSolution : « gallop --help » les montre toutes."); }
    if (words.length > most) { return fail("« ${words[most]} » est de trop."); }
    if (command == "lsp") { return runServer(VERSION); }
    if (request.output != null && command != "build") { return fail("« -o » ne s'utilise qu'avec « build »."); }
    if (request.target != host() && command != "build") {
        let isWindows = request.target is Windows;
        return fail("« ${if (isWindows) "--windows" else "--arm64"} » ne s'utilise qu'avec « build ».\nPourquoi : un programme pour ${if (isWindows) "Windows" else "un processeur ARM64"} ne se lance pas ici.");
    }
    if (request.target is Windows) {
        if (request.isDebug) { return fail("« --debug » n'existe pas encore pour un programme Windows."); }
    }
    if (command == "debug") {
        if (ON_WINDOWS) { return fail("Suivre un programme pas à pas n'existe pas encore sous Windows."); }
        if (request.editor == null) {
            return fail("C'est l'éditeur qui lance « gallop debug ».\nSolution : dans VS Code, clique dans la marge devant une ligne, puis sur « Déboguer ».");
        }
        request.isDebug = true;
    }
    if (["new", "add", "remove", "update", "packages", "search", "login", "publish"].contains(command)) { return manage(command, words); }
    if (words.length == 0) { return runProject(request); }

    let path = words[0];
    if (!path.endsWith(".gp") || path == ".gp" || path.endsWith("/.gp")) { return fail("« ${path} » n'est pas un fichier .gp."); }
    let text = readFile(path) ?? return fail(readProblem(path));
    let source = Source { path: path, text: text };
    if (command is "tokens" or "tree") { return showFile(source, command == "tree"); }
    let folder = projectAround(path);
    if (folder == null) { return compile(request, Loader(source, plainProject(folderOf(path), source.report), [], false), defaultOutput(path)); }
    let project = Project { folder: folder, report: source.report };
    project.load();
    return if (isAccepted(source.report)) compile(request, Loader(source, project, [], false), defaultOutput(path)) else 1;
}

method(int) manage(command: string, words: string[]) {
    let first = if (words.length > 0) words[0] else null;
    if (command == "packages") { return listPackages(); }
    if (command == "login") { return login(); }
    if (command == "update") { return updatePackages(first); }
    if (command == "search") { return searchPackages(first); }
    if (first == null) {
        return fail("Il manque ${match (command) {
            "new" => "le nom du projet.\nSolution : écris « gallop new mon-jeu ».";
            "add" => "le nom du paquet, ou l'adresse de son dépôt git.\nSolution : écris « gallop add maths ».";
            "remove" => "le nom du paquet.\nSolution : écris « gallop remove couleurs ».";
            else => "la version.\nSolution : écris « gallop publish 1.0.0 ».";
            }}");
    }
    return match (command) {
        "new" => createProject(first);
        "add" => addPackage(first, if (words.length > 1) words[1] else null);
        "remove" => removePackage(first);
        else => publish(first, () => {
            let checked = runProject(CommandLine { command: "check" });
            return if (checked != 0) checked else testProject();
        });
    };
}

// Un projet sans aucun test peut aussi être publié.
method(int) testProject() {
    let project = openHere() ?? return 1;
    let hasTests = project.files().any(path => {
        let source = Source { path: path, text: readFile(path) ?? "" };
        return Parser { source: source, tokens: Lexer(source).run() }.run().tests.length > 0;
    });
    return if (hasTests) runProject(CommandLine { command: "test" }) else 0;
}

// La même commande, sans fichier : elle s'occupe du projet où l'on est.
method(int) runProject(request: CommandLine) {
    let command = request.command;
    if (projectAround("") == null) {
        return fail("Il manque le fichier.\nPourquoi : on ne peut s'en passer que dans un projet, créé par « gallop new ».\nSolution : écris « gallop ${command} fichier.gp ».");
    }
    let project = openHere() ?? return 1;
    let isWhole = command is "test" or "check";
    let files = if (isWhole) project.files() else [];
    let path = project.mainFile() ?? (if (files.length > 0) files[0] else null);
    if (path == null) {
        return fail("Ce projet n'a pas de fichier principal.\nSolution : ajoute « ${project.folder}main.gp »"
            + (if (project.root().name == "") "." else " ou « ${project.folder}${project.root().entryFile()} »."));
    }
    let text = readFile(path) ?? return fail(readProblem(path));
    let source = Source { path: path, text: text, report: project.report };
    if (command is "tokens" or "tree") { return showFile(source, command == "tree"); }
    let loader = Loader(source, project, [], false);
    for (let file in files) { loader.include(file); }
    return compile(request, loader, if (command == "build") project.folder + nameOf(project) else "");
}

// « gallop tokens » et « gallop tree » : ce fichier seul, sans ceux qu'il importe.
method(int) showFile(source: Source, isTree: bool) {
    let report = source.report;
    let tokens = Lexer(source).run();
    var program = Program { };
    if (isTree && report.errors == 0) { program = Parser { source: source, tokens: tokens }.run(); }
    if (!report.print()) { return 1; }
    if (!isTree) { showTokens(source, tokens); }
    else if (report.errors == 0) { showTree(source, program); }
    report.printCount();
    return if (report.errors > 0) 1 else 0;
}

method(bool) isBuilt(command: string) { return isLaunched(command) || command is "build" or "test"; }

// Vérifie ce programme et fait ce que demande la commande. `exe` : l'exécutable de « gallop build », sauf avec -o.
method(int) compile(request: CommandLine, loader: Loader, exe: string) {
    let command = request.command;
    let build = Build { };
    let bytes = translate(loader, request, build) ?? return if (loader.report.errors > 0 || isBuilt(command)) 1 else 0;
    build.editor = request.editor;
    var output = request.output ?? exe;
    if (request.target is Windows && !output.toLower().endsWith(".exe")) { output += ".exe"; }     // sans quoi il ne se lancerait pas
    return build.run(bytes, output, if (command == "build") null else request.programArgs);
}

// Vérifie le programme et en fait un exécutable ; null s'il est refusé, ou si cette commande n'en demande pas plus.
method(int[]?) translate(loader: Loader, request: CommandLine, build: Build) {
    let report = loader.report;
    let command = request.command;
    let args = request.programArgs;
    let path = loader.modules[0].source.path;
    loader.needsEngine = isBuilt(command);
    loader.target = request.target;
    let program = Declarations(loader.run());
    var typed: TypedProgram? = null;
    if (report.errors == 0) {
        let checker = Checker(program);
        program.run();
        typed = checker.run();
        if (report.errors == 0) { doubt(program, typed); }
        if (report.errors == 0 && command is "check" or "build") { advise(checker); }
    }
    if (!report.print()) { return null; }
    if (typed == null || report.errors > 0) { report.printCount(); return null; }
    if (command == "types") { showTypes(program, typed); }
    if (!isBuilt(command)) { return null; }
    if (command != "build" && report.messages.length > 0) { eprintln(""); }     // avant ce qu'affiche le programme

    let main = program.main;
    let isTest = command == "test";
    if (isTest && typed.tests.length == 0) {
        fail("Il n'y a aucun test dans ${if (request.words.length > 0) "« ${path} »" else "ce projet"}.\nSolution : ajoute « ${TEST_USAGE} ».");
        return null;
    }
    if (!isTest && main == null) {
        fail("« ${path} » ne dit pas par où commencer.\nSolution : ajoute « method main() { ... } ».");
        return null;
    }
    if (args.length > 0 && main != null && main.params.length == 0) {
        fail("« ${args[0]} » est de trop.\nSolution : " + (if (args[0].startsWith("-"))
            "place les options de gallop avant le fichier."
            else "pour que le programme le reçoive, déclare « method main(args: string[]) »."));
        return null;
    }
    if (request.target is Windows) { build.besides.pushAll(loader.besides); }
    build.usesC = program.modules.any(m => !m.isLibrary && m.tree.externs.any(e => !e.isMachine()));
    let links = linkOptions(program.modules);
    let isDebug = request.isDebug;
    try {
        let generator = Generator(program, typed, request.isLeakCheck, isTest, isDebug, request.target, request.command != "build", code => compileBridge(code, links, isDebug, request.target));
        let bytes = generator.run();
        build.map = generator.map;
        build.carried.pushAll(generator.carried);
        if (generator.carried.map(f => carriedRoom(f.size)).sum() > CARRIED_MOST) {
            fail("Les fichiers que ce programme emporte avec « inside » font plus d'un gigaoctet.\nSolution : laisse les plus gros à côté du programme.");
            return null;
        }
        return bytes;
    }
    catch (e: NoBridge) { fail(e.reason); }
    catch (e: EngineFault) { fail("${e}"); }
    return null;
}

// Nom par défaut de l'exécutable : « jeux/pong.gp » donne « pong ».
method(string) defaultOutput(path: string) {
    let name = path.split('/').pop();
    return name.substring(0, name.length - 3);
}

// Range un exécutable, et le lance au besoin.
class Build {
    var usesC: bool = false;        // il se sert de bibliothèques écrites en C
    var editor: string? = null;     // l'éditeur qui le suit pas à pas
    var map: DebugMap? = null;
    let carried: Carried[] = [];    // les fichiers qu'il emporte : voir carried.gp
    let besides: string[] = [];     // les DLL qu'il faut mettre à côté de lui pour le lancer

    // `args` : les arguments à donner au programme, ou null pour seulement l'écrire dans `output`.
    method(int) run(bytes: int[], output: string, args: string[]?) {
        if (args == null) { return write(bytes, output); }
        let folder = createTempFolder();
        if (folder == null) { return fail(NO_FOLDER); }
        let exe = "${folder}/programme${if (ON_WINDOWS) ".exe" else ""}";
        var exitCode = write(bytes, exe);
        for (let dll in besides) { copyFile(dll, "${folder}/${dll.split('/').last()}"); }
        if (exitCode == 0) { exitCode = if (let address = editor) follow(exe, args, address) else launch(exe, args); }
        // Windows garde parfois un instant le fichier d'un programme qui vient de finir.
        for (let i in 1..(if (ON_WINDOWS) 40 else 1)) { if (deleteWholeFolder(folder)) { break; } else if (ON_WINDOWS) { sleep(0.05); } }
        return exitCode;
    }

    private method(int) write(bytes: int[], exe: string) {
        if (folderExists(exe)) { return fail("« ${exe} » est déjà un dossier.\nSolution : donne un autre nom avec « -o »."); }
        let folder = folderOf(exe);
        if (folder != "" && !folderExists(folder)) { return fail("Je n'arrive pas à écrire « ${exe} » : le dossier « ${folder} » n'existe pas."); }
        deleteFile(exe);        // un programme en cours garde son fichier : le nouveau en prend le nom, sans y toucher
        if (!writeBytes(exe, bytes)) { return fail(cannotWrite(exe)); }
        if (let problem = carry(carried, exe)) { deleteFile(exe); return fail(problem); }
        return if (makeExecutable(exe)) 0 else fail("Je n'arrive pas à rendre « ${exe} » exécutable.");
    }

    private method(int) follow(exe: string, args: string[], address: string) {
        return DebugSession(map!, exe, args).run(address) ?? fail("Je n'arrive pas à attendre l'éditeur à l'adresse « ${address} ».");
    }

    method(int) launch(exe: string, args: string[]) {
        let exitCode = runProgram(exe, args);
        if (exitCode == null && usesC && !ON_WINDOWS && !fileExists(loaderOf(host() is LinuxArm))) {
            fail("Je n'arrive pas à lancer ce programme.\nPourquoi : il se sert d'une bibliothèque écrite en C, et il lui faut aussi celle du système, glibc, que cet ordinateur n'a pas.");
            return 127;
        }
        if (exitCode == null) { fail("Je n'arrive pas à lancer « ${exe} ».\nSolution : si ce dossier n'accepte pas les programmes, choisis-en un autre avec TMPDIR."); return 127; }
        let reason = if (ON_WINDOWS) null else stopReason(exitCode);        // sous Windows, il l'a déjà dit lui-même
        if (reason != null) { showProblem("Erreur", "Le programme s'est arrêté d'un coup : ${reason}"); }
        return exitCode;
    }

    // Pourquoi un programme s'est arrêté brusquement ; null si cela ne mérite pas de message, comme Ctrl-C.
    method(string?) stopReason(exitCode: int) {
        return match (exitCode - 128) { // le numéro du signal qui l'a arrêté
            4 => "le processeur ne connaît pas l'une de ses instructions.";
            6 => "c'est lui qui l'a demandé.";
            7 => "il a voulu lire une mémoire qui n'existe pas.";
            8 => "il a fait un calcul impossible.";
            9 => "c'est le système qui l'a arrêté.\nPourquoi : il n'y avait peut-être plus assez de mémoire.";
            11 => "il a touché à une mémoire interdite.\nPourquoi : cela vient sans doute d'une fonction d'un bloc « extern », à qui l'on a donné une mauvaise valeur.";
            15 => "un autre programme l'a demandé.";
            else => null;
        };
    }
}

test "nomme l'exécutable d'après le fichier" {
    check(defaultOutput("jeux/pong.gp") == "pong");
    check(defaultOutput("a.b.gp") == "a.b");
}

test "n'explique que les arrêts brutaux" {
    let build = Build { };
    check(build.stopReason(0) == null);
    check(build.stopReason(1) == null);
    check(build.stopReason(130) == null);           // Ctrl-C
    check(build.stopReason(139) != null);
}
