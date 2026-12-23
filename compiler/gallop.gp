// La commande « gallop » : ligne de commande et enchaînement des étapes.
import ast;
import c_program;
import checker;
import declarations;
import lexer;
import modules;
import parser;
import runtime;
import source;
import tokens;
import tree;
import typed;
import types;

method(string) usage() {
    return [
        "Gallop 0.1.0",
        "",
        "Usage :",
        "  gallop run fichier.gp [arguments]  compile et exécute ; les arguments vont à main(args)",
        "  gallop build fichier.gp [-o nom]   produit un exécutable natif",
        "  gallop check fichier.gp            vérifie sans compiler",
        "  gallop tokens fichier.gp           affiche le découpage en mots et symboles",
        "  gallop tree fichier.gp             affiche l'arbre syntaxique",
        "  gallop types fichier.gp            affiche le programme avec tous ses types",
        "  gallop emit-c fichier.gp           affiche le code C généré",
        "",
        "Options, à placer avant le fichier avec « run » :",
        "  -o NOM         nom de l'exécutable",
        "  --debug        sans optimisation, avec symboles pour gdb",
        "  --leak-check   signale en fin d'exécution les objets jamais libérés",
        "  --version      affiche la version",
        "",
        "Environnement :",
        "  GALLOP_CC      compilateur C à utiliser (cc par défaut)",
        "  GALLOP_CFLAGS  options supplémentaires pour ce compilateur",
    ].join("\n");
}

// Un message sans endroit précis dans le programme. Renvoie le code de fin de gallop.
method(int) fail(message: string) {
    eprintln("gallop: ${message}");
    return 1;
}

method(int) main(args: string[]) {
    var command: string? = null;
    var path: string? = null;
    var output: string? = null;
    var isDebug = false;
    var isLeakCheck = false;
    let programArgs: string[] = []; // ce qui suit le fichier dans « gallop run »
    for (var i = 0; i < args.length; i++) {
        let a = args[i];
        if (path != null && command != null && command == "run") { programArgs.push(a); continue; }
        if (a == "-h" || a == "--help" || a == "help") { println(usage()); return 0; }
        if (a == "--version") { println("Gallop 0.1.0"); return 0; }
        if (a == "--debug") { isDebug = true; }
        else if (a == "--leak-check") { isLeakCheck = true; }
        else if (a == "-o") {
            i++;
            if (i == args.length) { return fail("« -o » doit être suivi d'un nom"); }
            output = args[i];
        }
        else if (a.startsWith("-")) { return fail("option inconnue « ${a} » ; voir gallop --help"); }
        else if (command == null) { command = a; }
        else if (path == null) { path = a; }
        else { return fail("argument en trop « ${a} »"); }
    }
    if (command == null) { eprintln(usage()); return 2; }
    if (!["run", "build", "check", "emit-c", "tokens", "tree", "types"].contains(command)) {
        return fail("commande inconnue « ${command} » ; voir gallop --help");
    }
    if (path == null) { return fail("fichier manquant : gallop ${command} fichier.gp"); }
    if (output != null && command != "build") { return fail("« -o » ne s'utilise qu'avec « build »"); }
    if (!path.endsWith(".gp") || path == ".gp" || path.endsWith("/.gp")) {
        return fail("« ${path} » n'est pas un fichier .gp");
    }
    let text = readFile(path);
    if (text == null) { return fail(readProblem(path)); }

    let source = Source { path: path, text: text };
    if (command == "tokens" || command == "tree") { return showFile(source, command == "tree"); }
    let c = translate(source, command, programArgs, isDebug, isLeakCheck);
    if (c == null) { return if (source.report.errors > 0 || needsMain(command)) 1 else 0; }
    if (command == "emit-c") { printf(c); return 0; }
    return Build { isDebug: isDebug, code: c }.run(path, output, if (command == "run") programArgs else null);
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

method(bool) needsMain(command: string) { return command != "check" && command != "types"; }

// Vérifie le programme et le traduit en C ; null s'il est refusé, ou si cette commande n'en demande pas plus.
method(string?) translate(source: Source, command: string, args: string[], isDebug: bool, isLeakCheck: bool) {
    let report = source.report;
    let program = Declarations(Loader(source).run());
    var typed = TypedProgram { };
    if (report.errors == 0) {
        program.run();
        typed = Checker(program).run();
    }
    if (!report.print()) { return null; }
    if (report.errors > 0) { report.printCount(); return null; }
    if (command == "types") { showTypes(program, typed); }
    if (!needsMain(command)) { return null; }

    let main = program.main;
    if (main == null) {
        fail("${source.path} : aucun point d'entrée ; ajoutez « method main() { ... } »");
        return null;
    }
    if (args.length > 0 && main.params.length == 0) {
        fail("argument en trop « ${args[0]} » : " + (if (args[0].startsWith("-"))
            "les options de gallop se placent avant le fichier"
            else "pour en recevoir, déclarez « method main(args: string[]) »"));
        return null;
    }
    return ProgramWriter(program, typed, isDebug, isLeakCheck).run(runtimeText());
}

// Fait un exécutable du code C, et le lance au besoin.
class Build {
    let isDebug: bool;
    let code: string;

    // `args` : les arguments à donner au programme, ou null pour ne pas le lancer.
    method(int) run(path: string, output: string?, args: string[]?) {
        let folder = createTempFolder();
        if (folder == null) { return fail("impossible de créer un dossier temporaire ; vérifiez TMPDIR"); }
        let source = "${folder}/programme.c";
        let exe = if (args != null) "${folder}/programme" else if (output != null) output else defaultOutput(path);
        var exitCode = 0;
        if (!writeFile(source, code)) { exitCode = fail("impossible d'écrire « ${source} » (disque plein ?)"); }
        else if (!compile(source, exe)) { exitCode = fail("la compilation native a échoué"); }
        else if (args != null) { exitCode = launch(exe, args); }
        deleteFile(source);
        if (args != null) { deleteFile(exe); }
        deleteFolder(folder);
        return exitCode;
    }

    // Nom par défaut de l'exécutable : « jeux/pong.gp » donne « pong ».
    method(string) defaultOutput(path: string) {
        let name = path.split('/').pop();
        return name.substring(0, name.length - 3);
    }

    method(bool) compile(source: string, exe: string) {
        let chosen = getEnv("GALLOP_CC");
        let cc = if (chosen != null && chosen != "") chosen else "cc";
        let options = ["-std=gnu17", "-fwrapv", "-w"];
        if (isDebug) { options.push("-O0"); options.push("-g"); } else { options.push("-O2"); }
        let extra = getEnv("GALLOP_CFLAGS");
        if (extra != null) {
            for (let option in extra.split(' ')) { if (option != "") { options.push(option); } }
        }
        for (let option in [source, "-o", exe, "-lm"]) { options.push(option); }
        return start(cc, options) == 0;
    }

    method(int) launch(exe: string, args: string[]) {
        let exitCode = start(exe, args);
        let reason = stopReason(exitCode);
        if (reason != null) { eprintln("gallop: programme interrompu : ${reason}"); }
        return exitCode;
    }

    method(int) start(program: string, args: string[]) {
        let exitCode = runProgram(program, args);
        if (exitCode != null) { return exitCode; }
        eprintln("gallop: impossible de lancer « ${program} »");
        return 127;
    }

    // Pourquoi un programme s'est arrêté brusquement ; null si cela ne mérite pas de message, comme Ctrl-C.
    method(string?) stopReason(exitCode: int) {
        return match (exitCode - 128) { // le numéro du signal qui l'a arrêté
            4 => "instruction inconnue du processeur";
            6 => "arrêt d'urgence";
            7 => "accès impossible à la mémoire";
            8 => "calcul impossible";
            9 => "arrêté par le système (mémoire insuffisante ?)";
            11 => "accès interdit à la mémoire (récursion infinie ?)";
            15 => "arrêt demandé par un autre programme";
            else => null;
        };
    }
}
