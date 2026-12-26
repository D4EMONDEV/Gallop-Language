// Un dossier provisoire s'efface à la fin du programme, quelle qu'elle soit, même plein ou protégé.
exception Rate { }

method main(args: string[]) {
    if (args.length > 0) { fini(args[0], args[1]); return; }
    let d = createTempFolder()!;
    for (let fin in ["normale", "exit", "erreur", "arrêt", "tâche", "déplacé"]) {
        // Ce programme se relance lui-même : $PPID est son numéro.
        let code = runProgram("sh", ["-c", "TMPDIR=\"$1\" /proc/$PPID/exe \"$2\" \"$1\" 2> /dev/null", "sh", d, fin]) ?? -1;
        println("${fin} : code ${code}, reste ${listFolder(d)!}");
    }
}

method fini(fin: string, dehors: string) {
    let a = createTempFolder()!;
    let b = createTempFolder()!;
    createFolder("${a}/un/deux");
    writeFile("${a}/un/deux/trois.txt", "3");
    createFolder("${a}/un/interdit/dessous");
    runProgram("chmod", ["500", "${a}/un/deux"]);
    runProgram("chmod", ["0", "${a}/un/interdit"]);
    println("  ${(listFolder(dehors) ?? []).length} dossiers, ${a != b}");
    match (fin) {
        "exit" => exit(3);
        "erreur" => throw Rate { };
        "arrêt" => println([1][a.length]);
        "tâche" => start(() => { createTempFolder(); exit(4); }).wait();
        "déplacé" => println("  ${moveFolder(a, "${dehors}/gardé")}");
        else => deleteFolder(b);
    }
}
