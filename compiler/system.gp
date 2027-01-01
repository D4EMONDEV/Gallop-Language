// Ce qui change d'un système à l'autre dans la commande « gallop » elle-même. Ce fichier est celui de Linux ; dans gallop.exe, compiler/windows/ en a
// un autre, avec les mêmes noms. Les programmes, eux, n'ont pas ce souci : c'est le moteur qui s'occupe des différences.

import target;

extern "machine" {
    private method(bool) onArm();
    private method(int) common();
    private method poke(at: int, value: int);
}

let ON_WINDOWS = false;

private let TIED = 392;             // de même dans runtime/engine/machine.gp

// La machine où tourne cette commande : c'est pour elle que sont les programmes, sauf demande contraire.
method(Target) host() { return if (onArm()) Target.LinuxArm else Target.Linux; }

// Ce chemin part-il de la racine, et non du dossier où l'on est ?
method(bool) isWholePath(path: string) { return path.startsWith("/"); }

// La racine d'un disque : aucun dossier ne la contient.
method(bool) isTopFolder(folder: string) { return folder == "/"; }

// Un chemin donné sur la ligne de commande, avec des « / ».
method(string) plainPath(path: string) { return path; }

// Le programme que lance « gallop run » s'arrête avec lui, même si l'on tue gallop : « timeout 5 gallop run x.gp » ne laisse rien derrière.
method stopTogether() { poke(common() + TIED, 1); }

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

test "n'explique que les arrêts brutaux" {
    check(stopReason(0) == null);
    check(stopReason(1) == null);
    check(stopReason(130) == null);           // Ctrl-C
    check(stopReason(139) != null);
}
