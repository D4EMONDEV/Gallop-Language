// Sortie d'erreur, programmes lancés, réglages du système, dossiers provisoires. systeme.err : ce qui doit aller sur la
// sortie d'erreur.
class Outil {
    var nom: string = "echo";
    method(string) change() { nom = "programme-absent-" + "0"; return "avant le changement"; }
}

method(string) ajoute(a: string, b: string) { return a + b; }

method fin(titre: string, code: int?) { println("${titre} : ${if (code != null) "${code}" else "pas lancé"}"); }

method main() {
    eprintln("une ligne");
    eprintf("sans retour, ");
    eprintf('c');
    eprintln();
    eprintln(12.5);
    eprintln("");
    eprintln("${1 + 1} é 🐎");

    // Ce qui est déjà affiché passe avant ce qu'affiche l'autre programme, même sans fin de ligne.
    printf("d'abord, ");
    fin("echo", runProgram("echo", ["ensuite"]));
    // Un argument reste entier, quoi qu'il contienne.
    fin("printf", runProgram("printf", ["<%s>\n", "deux mots", "", "$HOME", "* ; ls", "l'\"été\""]));
    fin("cat", runProgram("cat", [])); // lit systeme.in, comme le programme lui-même
    fin("exit 7", runProgram("sh", ["-c", "exit 7"]));
    fin("signal 9", runProgram("sh", ["-c", "kill -9 $$"]));
    fin("absent", runProgram("programme-absent-0", []));
    fin("vide", runProgram("", []));
    fin("dossier", runProgram("/", []));
    fin("code 0", runProgram("echo", ["a\0b"]));
    let o = Outil { };
    fin("ordre", runProgram(o.nom, [o.change(), ajoute("x", "y")]));
    let options = ["-c"];
    options.push(ajoute("exit ", "3"));
    fin("tableau", runProgram(ajoute("s", "h"), options));

    println(getEnv("PATH") != null);
    let absent = getEnv(ajoute("PAS_", "DEFINI"));
    println("${absent == null} ${getEnv("") == null} ${getEnv("PATH=") == null} ${getEnv("PATH\0") == null}");

    let a = createTempFolder();
    let b = createTempFolder();
    if (a == null || b == null) { return; }
    println("${a == b} ${a.contains("/gallop-")} ${fileExists(a)}");
    let fichier = ajoute(a, "/note é.txt");
    println("${writeFile(fichier, "bonjour\n")} ${runProgram("cat", [fichier])!}");
    println("dossier plein : ${deleteFolder(a)}, dossier comme fichier : ${deleteFile(a)}");
    println("fichier comme dossier : ${deleteFolder(fichier)}, code 0 : ${deleteFile(fichier + "\0")}");
    println("${fileExists(fichier)} ${deleteFile(fichier)} ${fileExists(fichier)} ${deleteFile(fichier)}");
    deleteFolder(ajoute(b, "/"));
    println("${deleteFolder(a)} ${deleteFolder(a)} ${deleteFolder(b)}");
}
