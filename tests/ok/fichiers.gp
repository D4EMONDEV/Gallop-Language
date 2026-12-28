// Les fichiers créés vont dans le dossier temporaire donné en argument.
class Journal {
    let chemin: string;
    var lignes: int = 0;
    method(bool) note(texte: string) {
        lignes += 1;
        return appendFile(chemin, "${lignes}. ${texte}\n");
    }
}

class Cible {
    var chemin: string;
    method(string) deplace(vers: string) {
        chemin = vers;
        return "avant de partir";
    }
}

method montre(titre: string, lignes: string[]?) {
    if (lignes == null) { println("${titre} : illisible"); return; }
    println("${titre} : ${lignes.length} [${lignes.join("|")}]");
}

method(int) taille(chemin: string) {
    let texte = readFile(chemin);
    if (texte == null) { return -1; }
    return texte.length;
}

method main(args: string[]) {
    println("${args.length} ${args[1]} ${args[2].length} [${args[3]}]");
    let dossier = args[0];
    let notes = dossier + "/notes été.txt";

    println("${fileExists(notes)} ${fileExists(dossier)} ${taille(notes)} ${taille(dossier)}");
    println(writeFile(notes, "un\ndeux €\n"));
    println("${fileExists(notes)} ${taille(notes)}");
    println(appendFile(notes, "trois"));
    montre("notes", readLines(notes));
    println(writeFile(notes, "remplacé"));
    let relu = readFile(notes);
    if (relu != null) { println("${relu} ${relu.toInt() == null}"); }
    println(writeFile(notes, ""));
    println(readFile(notes)! == "");
    montre("vidé", readLines(notes));

    let journal = Journal { chemin: "${dossier}/journal" };
    for (let mot in ["a", "b", "c"]) { if (!journal.note(mot)) { println("raté"); } }
    montre("journal", readLines(journal.chemin));

    // Échecs : dossier absent, dossier à la place d'un fichier, disque plein, chemins impossibles.
    println(writeFile(dossier + "/absent/x.txt", "x"));
    println(appendFile(dossier, "x"));
    println(writeFile("/dev/full", "x"));
    println(readFile("") == null);
    println(writeFile("${dossier}/a${char(0)}b", "x"));
    println(fileExists("${dossier}/a"));
    println(fileExists("${notes}${char(0)}"));

    // Fichiers venus d'ailleurs.
    montre("windows", readLines("donnees/windows.txt"));
    let windows = readFile("donnees/windows.txt")!;
    println("${windows.length} ${windows.startsWith("premi")} ${windows.contains("\r\n")}");
    montre("latin1", readLines("donnees/latin1.txt"));
    montre("vide", readLines("donnees/vide.txt"));
    let zero = readLines("donnees/zero.txt")!;
    println("${zero.length} ${zero[0].length} ${int(zero[0][1])}");
    montre("absent", readLines("donnees/absent.txt"));

    // Un gros fichier, relu à l'identique ; un fichier spécial, sans taille connue.
    let morceaux: string[] = [];
    for (var i = 0; i < 20000; i++) { morceaux.push("ligne ${i} é"); }
    let gros = morceaux.join("\n");
    println(writeFile(notes, gros) && readFile(notes)! == gros);
    println(readLines(notes)!.length);
    println(readFile(if (fileExists("/proc/self/stat")) "/proc/self/stat" else notes)!.length > 0);         // Windows n'en a pas

    // Le chemin est évalué avant le texte, et avant l'écriture.
    println(writeFile(readFile(notes)!.substring(0, 5) + "/x", "${writeFile(notes, "autre")}"));
    println(readFile(notes)!);
    let cible = Cible { chemin: dossier + "/depart" };
    println(writeFile(cible.chemin, cible.deplace(dossier + "/arrivee")));
    println("${fileExists(dossier + "/depart")} ${fileExists(cible.chemin)}");
    println([notes, "rien"].filter(c => fileExists(c)).length);
}
