// La commande « gallop » : ligne de commande et enchaînement des étapes.
import ast;
import c_compiler;
import c_output;
import c_program;
import checker;
import commands;
import declarations;
import externs;
import lexer;
import lsp;
import m_elf;
import m_program;
import modules;
import parser;
import project;
import runtime;
import source;
import tokens;
import tree;
import typed;
import types;

method(string) usage() {
    return [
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
        "  gallop emit-c fichier.gp           affiche le code C généré",
        "  gallop lsp                         répond à un éditeur de texte, qui le lance lui-même",
        "",
        "Projets :",
        "  gallop new mon-jeu                 crée un dossier avec gallop.toml, main.gp et .gitignore",
        "  gallop run [arguments]             sans fichier, ces commandes s'occupent du projet où l'on est :",
        "  gallop build, test, check          son main.gp, ou tous ses fichiers pour « test » et « check »",
        "  gallop add adresse [1.2.0]         ajoute le paquet d'un dépôt git, ou d'un dossier",
        "  gallop remove nom                  retire un paquet",
        "  gallop update [nom]                passe aux versions les plus récentes qui conviennent",
        "  gallop packages                    télécharge les paquets qui manquent, et en donne la liste",
        "  gallop publish 1.2.0               lance les tests, puis pose l'étiquette git de cette version",
        "",
        "Options, à placer avant le fichier avec « run » :",
        "  -o NOM         nom de l'exécutable",
        "  --debug        sans optimisation, avec symboles pour gdb",
        "  --leak-check   signale en fin d'exécution les objets jamais libérés",
        "  --native       essai : écrit lui-même le code machine, sans compilateur C ; tout n'est pas encore possible ainsi",
        "  --version      affiche la version",
        "  --             ce qui suit va au programme",
        "",
        "Environnement :",
        "  GALLOP_CC      compilateur C à utiliser, au lieu de cc, gcc ou clang",
        "  GALLOP_CFLAGS  options supplémentaires pour ce compilateur",
    ].join("\n");
}

// Ce que demande la ligne de commande.
class CommandLine {
    var command: string = "";
    let words: string[] = [];       // le fichier, le nom d'un paquet...
    let programArgs: string[] = []; // ce qui suit le fichier dans « gallop run »
    var output: string? = null;
    var isDebug: bool = false;
    var isLeakCheck: bool = false;
    var isNative: bool = false;     // en code machine, sans passer par le C

    // Le code de fin s'il n'y a rien de plus à faire.
    method(int?) read(args: string[]) {
        var isForProgram = false;   // la suite va au programme
        for (var i = 0; i < args.length; i++) {
            let a = args[i];
            if (isForProgram) { programArgs.push(a); continue; }
            if (a == "-h" || a == "--help" || a == "help") { println(usage()); return 0; }
            if (a == "--version") { println(VERSION); return 0; }
            if (a == "--debug") { isDebug = true; }
            else if (a == "--leak-check") { isLeakCheck = true; }
            else if (a == "--native") { isNative = true; }
            else if (a == "-o") {
                i++;
                if (i == args.length) { return fail("« -o » doit être suivi d'un nom"); }
                output = args[i];
            }
            else if (a == "--stdio" && command == "lsp") { continue; }  // que beaucoup d'éditeurs ajoutent
            else if (a == "--" && command == "run") { isForProgram = true; }
            else if (a.startsWith("-")) { return fail("option inconnue « ${a} » ; voir gallop --help"); }
            else if (command == "") { command = a; }
            else {
                // Dans un projet, « gallop run zoé » lance main.gp.
                if (command == "run" && !a.endsWith(".gp") && projectAround("") != null) { programArgs.push(a); } else { words.push(a); }
                isForProgram = command == "run";
            }
        }
        return null;
    }
}

// Le nombre de mots qui suivent cette commande, au plus ; null si elle n'existe pas.
private method(int?) mostWords(command: string) {
    return match (command) {
        "run", "build", "test", "check", "emit-c", "tokens", "tree", "types", "new", "remove", "update", "publish" => 1;
        "add" => 2;
        "packages", "lsp" => 0;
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
    if (most == null) { return fail("commande inconnue « ${command} » ; voir gallop --help"); }
    if (words.length > most) { return fail("argument en trop « ${words[most]} »"); }
    if (command == "lsp") { return runServer(VERSION); }
    if (request.isNative && !["run", "build", "test"].contains(command)) { return fail("« --native » ne s'utilise qu'avec « run », « build » et « test »"); }
    if (request.isNative && request.isDebug) { return fail("« --debug » n'existe pas encore avec « --native »"); }
    if (request.output != null && command != "build") { return fail("« -o » ne s'utilise qu'avec « build »"); }
    if (["new", "add", "remove", "update", "packages", "publish"].contains(command)) { return manage(command, words); }
    if (words.length == 0) { return runProject(request); }

    let path = words[0];
    if (!path.endsWith(".gp") || path == ".gp" || path.endsWith("/.gp")) { return fail("« ${path} » n'est pas un fichier .gp"); }
    let text = readFile(path);
    if (text == null) { return fail(readProblem(path)); }
    let source = Source { path: path, text: text };
    if (command == "tokens" || command == "tree") { return showFile(source, command == "tree"); }
    let folder = projectAround(path);
    if (folder == null) { return compile(request, Loader(source, plainProject(folderOf(path), source.report), [], false), defaultOutput(path)); }
    let project = Project { folder: folder, report: source.report };
    project.load();
    return if (isAccepted(source.report)) compile(request, Loader(source, project, [], false), defaultOutput(path)) else 1;
}

method(int) manage(command: string, words: string[]) {
    let first = if (words.length > 0) words[0] else null;
    if (command == "packages") { return listPackages(); }
    if (command == "update") { return updatePackages(first); }
    if (first == null) {
        return fail("il manque ${match (command) {
            "new" => "le nom du projet : gallop new mon-jeu";
            "add" => "l'adresse du paquet : gallop add https://exemple.fr/zoe/couleurs";
            "remove" => "le nom du paquet : gallop remove couleurs";
            else => "la version : gallop publish 1.0.0";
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
    let project = openHere();
    if (project == null) { return 1; }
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
        return fail("fichier manquant : gallop ${command} fichier.gp ; sans fichier, il faut être dans un projet, créé par « gallop new »");
    }
    let project = openHere();
    if (project == null) { return 1; }
    let isWhole = command == "test" || command == "check";
    let files = if (isWhole) project.files() else [];
    let path = project.mainFile() ?? (if (files.length > 0) files[0] else null);
    if (path == null) {
        return fail("ce projet n'a pas de fichier principal : ajoutez ${project.folder}main.gp"
            + (if (project.root().name == "") "" else " ou ${project.folder}${project.root().entryFile()}"));
    }
    let text = readFile(path);
    if (text == null) { return fail(readProblem(path)); }
    let source = Source { path: path, text: text, report: project.report };
    if (command == "tokens" || command == "tree") { return showFile(source, command == "tree"); }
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

method(bool) needsC(command: string) { return command != "check" && command != "types"; }

// Vérifie ce programme et fait ce que demande la commande. `exe` : l'exécutable de « gallop build », sauf avec -o.
method(int) compile(request: CommandLine, loader: Loader, exe: string) {
    let command = request.command;
    let build = Build { isDebug: request.isDebug };
    let c = translate(loader, request, build);
    if (c == null) { return if (loader.report.errors > 0 || needsC(command)) 1 else 0; }
    if (command == "emit-c") { printf(c); return 0; }
    build.code = c;
    return build.run(request.output ?? exe, if (command == "build") null else request.programArgs);
}

// Vérifie le programme et le traduit en C ; null s'il est refusé, ou si cette commande n'en demande pas plus.
method(string?) translate(loader: Loader, request: CommandLine, build: Build) {
    let report = loader.report;
    let command = request.command;
    let args = request.programArgs;
    let path = loader.modules[0].source.path;
    loader.isNative = request.isNative;
    let program = Declarations(loader.run());
    var typed: TypedProgram? = null;
    if (report.errors == 0) {
        let checker = Checker(program);
        program.run();
        typed = checker.run();
    }
    if (!report.print()) { return null; }
    if (typed == null || report.errors > 0) { report.printCount(); return null; }
    if (command == "types") { showTypes(program, typed); }
    if (!needsC(command)) { return null; }

    let main = program.main;
    let isTest = command == "test";
    if (isTest && typed.tests.length == 0) {
        fail("${if (request.words.length > 0) path else "ce projet"} : aucun test ; ajoutez « ${TEST_USAGE} »");
        return null;
    }
    if (!isTest && main == null) {
        fail("${path} : aucun point d'entrée ; ajoutez « method main() { ... } »");
        return null;
    }
    if (args.length > 0 && main != null && main.params.length == 0) {
        fail("argument en trop « ${args[0]} » : " + (if (args[0].startsWith("-"))
            "les options de gallop se placent avant le fichier"
            else "pour en recevoir, déclarez « method main(args: string[]) »"));
        return null;
    }
    let blocks = program.modules.filter(m => !m.isLibrary).map(m => m.tree.externs).flatten();
    build.usesShared = blocks.any(e => e.isShared());
    build.usesC = blocks.any(e => !e.isShared());
    if (request.isNative) {
        try { build.bytes = Generator(program, typed, request.isLeakCheck, isTest).run(); }
        catch (e: NotYet) { fail("${e}"); return null; }
        return "";
    }
    build.links = linkOptions(program.modules);
    return ProgramWriter(program, typed, build.isDebug, request.isLeakCheck, isTest).run(runtimeText());
}

// Nom par défaut de l'exécutable : « jeux/pong.gp » donne « pong ».
method(string) defaultOutput(path: string) {
    let name = path.split('/').pop();
    return name.substring(0, name.length - 3);
}

private let CLANG_CHECKS: string[3] = ["-Wno-everything", "-Werror=incompatible-pointer-types", "-Werror=implicit-function-declaration"];
private let C_HINT = " : le programme utilise du C ; vérifiez ses blocs « extern », et que les bibliothèques citées par « link » "
    + "sont installées";

// Réussit si le compilateur C « $0 » marche, mais ne connaît pas stdio.h.
private let FINDS_NO_LIBRARY = "exec 2>/dev/null; echo | \"$0\" -E -x c - >/dev/null && ! echo '#include <stdio.h>' | \"$0\" -E -x c - >/dev/null";

// À partir de cette taille, le code C se compile plus vite en plusieurs morceaux à la fois : GCC le découpe avec -flto.
private let MANY = 500_000;

// Réussit si le compilateur C « $0 » est GCC et sait le faire. L'essai s'écrit dans « $1 ».
private let SPLITS = "exec 2>/dev/null; \"$0\" --version | grep -q 'Free Software' "
    + "&& echo 'int main(void) { return 0; }' | \"$0\" -flto=auto -x c - -o \"$1\"";

// Fait un exécutable du code C, et le lance au besoin.
class Build {
    let isDebug: bool;
    var code: string = "";
    var bytes: int[] = [];          // ou l'exécutable lui-même, sans passer par le C
    var links: string[] = [];       // voir linkOptions
    var usesC: bool = false;        // il a des blocs « extern » qui nomment un fichier du C
    var usesShared: bool = false;   // ou une bibliothèque déjà installée

    // `args` : les arguments à donner au programme, ou null pour seulement l'écrire dans `output`.
    method(int) run(output: string, args: string[]?) {
        let folder = createTempFolder();
        if (folder == null) { return fail("impossible de créer un dossier temporaire ; vérifiez TMPDIR"); }
        let source = "${folder}/programme.c";
        let exe = if (args != null) "${folder}/programme" else output;
        var exitCode = 0;
        if (folderExists(exe)) { exitCode = fail("« ${exe} » est déjà un dossier ; donnez un autre nom avec -o"); }
        else if (bytes.length > 0) {
            // Un programme en cours garde son fichier : le nouveau en prend le nom, sans y toucher.
            deleteFile(exe);
            if (!writeBytes(exe, bytes) || !makeExecutable(exe)) { exitCode = fail("impossible d'écrire « ${exe} » (disque plein ?)"); }
            else if (args != null) { exitCode = launch(exe, args); }
        }
        else if (!writeFile(source, code)) { exitCode = fail("impossible d'écrire « ${source} » (disque plein ?)"); }
        else if (let reason = compile(source, exe)) { exitCode = fail(reason); }
        else if (args != null) { exitCode = launch(exe, args); }
        deleteFile(source);
        if (args != null) { deleteFile(exe); }
        deleteFolder(folder);
        return exitCode;
    }

    // Null, ou pourquoi l'exécutable n'est pas fait.
    method(string?) compile(source: string, exe: string) {
        let chosen = getEnv("GALLOP_CC") ?? "";
        let release = () => readFile("/etc/os-release") ?? "";
        for (let cc in compilersToTry(chosen)) {
            let isSplit = canSplit(cc, "${source}.essai");
            var exitCode = runProgram(cc, optionsFor(cc, source, exe, isSplit));
            if (isSplit && (exitCode ?? 1) != 0) { exitCode = runProgram(cc, optionsFor(cc, source, exe, false)); }
            if (exitCode == null) { continue; }     // il n'est pas installé
            if (exitCode == 0) { return null; }
            if ((runProgram("sh", ["-c", FINDS_NO_LIBRARY, cc]) ?? 1) == 0) { return missingLibrary(cc, release()); }
            return "la compilation native a échoué${if (usesC) C_HINT else ""}";
        }
        return missingCompiler(chosen, release());
    }

    // Jamais avec du C écrit ailleurs : découpé ainsi, GCC suppose que les deux côtés décrivent leurs struct de la même façon.
    method(bool) canSplit(cc: string, trial: string) {
        if (isDebug || usesC || code.length < MANY || getEnv("GALLOP_CFLAGS") != null) { return false; }
        let isGood = (runProgram("sh", ["-c", SPLITS, cc, trial]) ?? 1) == 0;
        deleteFile(trial);
        return isGood;
    }

    method(string[]) optionsFor(cc: string, source: string, exe: string, isSplit: bool) {
        let options = ["-std=gnu17", "-fwrapv"];
        if (isSplit) { options.push("-flto=auto"); }
        // Avec -w, Clang accepterait une fonction inconnue, ou une adresse à la place d'une autre. GCC les refuse toujours.
        if (!usesC || !cc.contains("clang")) { options.push("-w"); }
        else { options.pushAll(CLANG_CHECKS); }
        if (isDebug) { options.push("-O0"); options.push("-g"); } 
        else { options.push("-O2"); options.push("-funswitch-loops"); } // sort des boucles les vérifications d'indices qui n'y changent pas
        let extra = getEnv("GALLOP_CFLAGS");
        if (extra != null) {
            for (let option in extra.split(' ')) { if (option != "") { options.push(option); } }
        }
        return options + [source, "-o", exe] + links;
    }

    method(int) launch(exe: string, args: string[]) {
        let exitCode = runProgram(exe, args);
        if (exitCode == null && usesShared && !fileExists(LOADER)) {
            fail("ce programme se sert d'une bibliothèque écrite en C : il lui faut aussi celle du système, glibc, que cet ordinateur n'a pas");
            return 127;
        }
        if (exitCode == null) { fail("impossible de lancer « ${exe} » ; si ce dossier n'accepte pas les programmes, choisissez-en un autre avec TMPDIR"); return 127; }
        let reason = stopReason(exitCode);
        if (reason != null) { eprintln("gallop: programme interrompu : ${reason}"); }
        return exitCode;
    }

    // Pourquoi un programme s'est arrêté brusquement ; null si cela ne mérite pas de message, comme Ctrl-C.
    method(string?) stopReason(exitCode: int) {
        return match (exitCode - 128) { // le numéro du signal qui l'a arrêté
            4 => "instruction inconnue du processeur";
            6 => "arrêt d'urgence";
            7 => "accès impossible à la mémoire";
            8 => "calcul impossible";
            9 => "arrêté par le système (mémoire insuffisante ?)";
            11 => "accès interdit à la mémoire (récursion infinie, ou tableaux de taille fixe trop grands ?)";
            15 => "arrêt demandé par un autre programme";
            else => null;
        };
    }
}

test "nomme l'exécutable d'après le fichier" {
    check(defaultOutput("jeux/pong.gp") == "pong");
    check(defaultOutput("a.b.gp") == "a.b");
}

test "n'explique que les arrêts brutaux" {
    let build = Build { isDebug: false };
    check(build.stopReason(0) == null);
    check(build.stopReason(1) == null);
    check(build.stopReason(130) == null);           // Ctrl-C
    check(build.stopReason(139) != null);
}
