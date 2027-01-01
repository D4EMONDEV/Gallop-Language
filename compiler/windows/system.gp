// Ce qui change d'un système à l'autre dans la commande « gallop » elle-même : la partie de Windows, qui remplace compiler/system.gp dans gallop.exe.
// Les méthodes de ce bloc sont celles du moteur, voir runtime/engine/windows/system.gp.
import target;

extern "machine" {
    private method(int) ask(name: string, args: int[]);
    private method(int) askShort(name: string, args: int[]);
    private method(int) addressOf(text: string);
    private method(int) common();
    private method(int) peek(at: int);
    private method(int) peek4(at: int);
    private method poke(at: int, value: int);
    private method poke4(at: int, value: int);
}

let ON_WINDOWS = true;

method(Target) host() { return Target.Windows; }

// C:/jeux ou //serveur/jeux : un chemin qui ne part pas du dossier où l'on est.
method(bool) isWholePath(path: string) { return path.startsWith("/") || isDrive(path) && path.length > 2 && path[2] == '/'; }
private method(bool) isDrive(path: string) {
    return path.length > 1 && path[1] == ':' && (path[0] >= 'a' && path[0] <= 'z' || path[0] >= 'A' && path[0] <= 'Z');
}

// La racine d'un disque : aucun dossier ne la contient.
method(bool) isTopFolder(folder: string) { return folder == "/" || folder.length == 3 && isWholePath(folder); }

// Le programme que lance « gallop run » s'arrête avec lui, même si l'on tue gallop depuis le gestionnaire des tâches ou un éditeur.
method stopTogether() { poke(common() + TIED, 1); }
private let TIED = 392;                 // de même dans runtime/engine/machine.gp

// Pourquoi le programme que l'on vient de lancer s'est arrêté brusquement ; null si cela ne mérite pas de message, comme Ctrl-C. Un programme en Gallop
// explique lui-même presque toutes ses fautes. Mais quand sa mémoire est abîmée, ou qu'une bibliothèque se trompe dans un fil à elle, Windows
// l'arrête sans le laisser parler.
method(string?) stopReason(exitCode: int) { return if (exitCode < 128) null else silentReason(peek(common() + ENDED)); }
private let ENDED = 408;                // de même dans runtime/engine/machine.gp

private method(string?) silentReason(code: int) {
    if (code >> 28 != 0xC) { return null; }         // ce n'est pas un code de Windows : le programme l'a choisi
    return match (code) {
        0xC000013A => null;                         // Ctrl-C
        0xC0000005 => "il a touché à une mémoire interdite.\nPourquoi : cela vient sans doute d'une bibliothèque, à qui l'on a donné une mauvaise valeur.";
        0xC0000006 => "il a voulu lire une mémoire qui n'existe pas.";
        0xC000001D => "le processeur ne connaît pas l'une de ses instructions.";
        0xC000008E, 0xC0000094, 0xC0000095 => "il a fait un calcul impossible.";
        0xC00000FD => "il n'y avait plus de place pour un appel de plus.";
        0xC0000374 => "sa mémoire est abîmée.\nPourquoi : une bibliothèque a sans doute écrit trop loin, ou libéré deux fois la même chose.";
        0xC0000409 => "il a trouvé une faute, et s'est arrêté exprès.\nPourquoi : cela vient sans doute d'une bibliothèque.";
        else => "Windows l'a arrêté, avec le code 0x${code.toHex().toUpper()}.";
    };
}

// Un chemin donné sur la ligne de commande, avec des « / ». La lettre du disque s'écrit toujours de la même façon : c:\jeux et C:/jeux sont le même
// dossier.
method(string) plainPath(path: string) {
    let plain = path.replace("\\", "/");
    return if (isDrive(plain)) plain.substring(0, 1).toUpper() + plain.substring(1) else plain;
}

private let TEXT = 24;                  // où commencent les octets d'un texte, et leur nombre
private let LENGTH = 16;
private let ROOM = 65536;
private let INPUT = -10;
private let OUTPUT = -11;
private let ERRORS = -12;

private method(int) pages() { return ask("VirtualAlloc", [0, ROOM, 0x3000, 4]); }
private method leavePages(at: int) { ask("VirtualFree", [at, 0, 0x8000]); }

// Écrit là ce texte par groupes de 16 bits, comme les veut Windows.
private method widen(text: string, to: int) {
    let object = addressOf(text);
    let count = askShort("MultiByteToWideChar", [65001, 0, object + TEXT, peek4(object + LENGTH), to, ROOM / 4]);
    poke4(to + count * 2, 0);
}

// Les messages d'erreur vont-ils sur un écran, qui peut les montrer en couleur ?
method(bool) areErrorsShown() {
    let room = pages();
    let isShown = askShort("GetConsoleMode", [ask("GetStdHandle", [ERRORS]), room]) != 0;
    leavePages(room);
    return isShown;
}

// Ce que l'on tape doit-il se voir ? Pas une clé. Sans écran, rien ne change.
method showTyping(isShown: bool) {
    let room = pages();
    let input = ask("GetStdHandle", [INPUT]);
    if (askShort("GetConsoleMode", [input, room]) != 0) {
        askShort("SetConsoleMode", [input, if (isShown) peek4(room) | ECHO else peek4(room) & ~ECHO]);
    }
    leavePages(room);
}
private let ECHO = 4;

// Lance ce programme, qui écrit dans les fichiers « out » et « err » de ce dossier. Un « git commit » qui lancerait gallop lui donnerait son propre
// dépôt : il ne le reçoit pas. 127 s'il est introuvable.
method(int) runInto(folder: string, program: string, args: string[]) {
    let room = pages();
    for (let name in ["GIT_DIR", "GIT_WORK_TREE", "GIT_INDEX_FILE", "GIT_PREFIX"]) { widen(name, room); askShort("SetEnvironmentVariableW", [room, 0]); }
    widen("GIT_TERMINAL_PROMPT", room);
    widen("0", room + 1024);
    askShort("SetEnvironmentVariableW", [room, room + 1024]);
    sleep(0.0);                         // ce qui attend encore d'être affiché ne doit pas aller dans ces fichiers
    let before = [ask("GetStdHandle", [INPUT]), ask("GetStdHandle", [OUTPUT]), ask("GetStdHandle", [ERRORS])];
    // Lire, écrire : un autre programme peut les lire en même temps. 3 : un fichier qui existe ; 2 : un nouveau.
    widen("NUL", room);
    let input = ask("CreateFileW", [room, 0x80000000, 3, 0, 3, 0, 0]);
    widen("${folder}/out", room);
    let output = ask("CreateFileW", [room, 0x40000000, 3, 0, 2, 0x80, 0]);
    widen("${folder}/err", room);
    let errors = ask("CreateFileW", [room, 0x40000000, 3, 0, 2, 0x80, 0]);
    askShort("SetStdHandle", [INPUT, input]);
    askShort("SetStdHandle", [OUTPUT, output]);
    askShort("SetStdHandle", [ERRORS, errors]);
    let code = runProgram(program, args);
    askShort("SetStdHandle", [INPUT, before[0]]);
    askShort("SetStdHandle", [OUTPUT, before[1]]);
    askShort("SetStdHandle", [ERRORS, before[2]]);
    askShort("CloseHandle", [input]);
    askShort("CloseHandle", [output]);
    askShort("CloseHandle", [errors]);
    leavePages(room);
    return code ?? 127;
}

test "reconnaît un chemin de Windows" {
    check(["C:/jeux", "c:/", "//serveur/jeux", "/a"].all(p => isWholePath(p)));
    check(["jeux", "../a", "C:", "C:jeux", "1:/a", ""].all(p => !isWholePath(p)));
    check(plainPath("c:\\jeux\\pong.gp") == "C:/jeux/pong.gp" && plainPath("..\\a/b") == "../a/b");
    check(isTopFolder("C:/") && isTopFolder("/") && !isTopFolder("C:/a/") && !isTopFolder("../"));
}

test "n'explique que les arrêts que Windows a voulus" {
    check([0, 1, 101, 139, 0xFFFFFFFF, 0xC000013A].all(c => silentReason(c) == null));
    check([0xC0000005, 0xC0000374, 0xC0000409].all(c => silentReason(c) != null));
    check(silentReason(0xC0000135) == "Windows l'a arrêté, avec le code 0xC0000135.");
}
