// Un programme à fenêtre se raccroche au terminal qui l'a lancé, sans quitter les fichiers vers lesquels il est déjà dirigé.
extern "user32.dll" { method(int64) CreateWindowExA(a: int64, b: int64, c: int64, d: int64, e: int64, f: int64, g: int64, h: int64, i: int64, j: int64, k: int64, l: int64); }

method main(args: string[]) {
    if (args.length > 1) {
        println("une sortie");
        eprintln("une erreur");
        println([1, 2][args.length]);
        println(CreateWindowExA(0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0));
        return;
    }
    let dossier = createTempFolder()!;
    writeFile(dossier + "/lance.cmd", "@echo off\r\n\"%~1\" essai essai > \"%~dp0sortie.txt\" 2> \"%~dp0erreurs.txt\"\r\nexit /b %ERRORLEVEL%\r\n");
    println(runProgram(dossier + "/lance.cmd", [args[0]]) ?? -1);
    printf(readFile(dossier + "/sortie.txt") ?? "rien\n");
    for (let ligne in (readFile(dossier + "/erreurs.txt") ?? "").split("\n")) { if (ligne.startsWith("une") || ligne.contains("La place")) { println(ligne); } }
}
