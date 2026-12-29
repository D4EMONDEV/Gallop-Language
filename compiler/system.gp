// Ce qui change d'un système à l'autre dans la commande « gallop » elle-même. Ce fichier est celui de Linux ; dans gallop.exe, compiler/windows/ en a
// un autre, avec les mêmes noms. Les programmes, eux, n'ont pas ce souci : c'est le moteur qui s'occupe des différences.

import target;

extern "machine" { private method(bool) onArm(); }

let ON_WINDOWS = false;

// La machine où tourne cette commande : c'est pour elle que sont les programmes, sauf demande contraire.
method(Target) host() { return if (onArm()) Target.LinuxArm else Target.Linux; }

// Ce chemin part-il de la racine, et non du dossier où l'on est ?
method(bool) isWholePath(path: string) { return path.startsWith("/"); }

// La racine d'un disque : aucun dossier ne la contient.
method(bool) isTopFolder(folder: string) { return folder == "/"; }

// Un chemin donné sur la ligne de commande, avec des « / ».
method(string) plainPath(path: string) { return path; }

// Les messages d'erreur vont-ils sur un écran, qui peut les montrer en couleur ?
method(bool) areErrorsShown() { return runProgram("test", ["-t", "2"]) == 0; }

// Ce que l'on tape doit-il se voir ? Pas une clé. Sans écran, rien ne change.
method showTyping(isShown: bool) {
    if (runProgram("test", ["-t", "0"]) == 0) { runProgram("stty", [if (isShown) "echo" else "-echo"]); }
}

private let SCRIPT = """
    unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX
    export GIT_TERMINAL_PROMPT=0
    folder=$1; shift
    exec "$@" > "$folder/out" 2> "$folder/err" < /dev/null
    """;

// Lance ce programme, qui écrit dans les fichiers « out » et « err » de ce dossier. Un « git commit » qui lancerait gallop lui donnerait son propre
// dépôt : il ne le reçoit pas. 127 s'il est introuvable.
method(int) runInto(folder: string, program: string, args: string[]) {
    return runProgram("sh", ["-c", SCRIPT, "gallop", folder, program] + args) ?? 127;
}
