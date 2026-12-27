// Fichiers et dossiers sous Windows : effacer, copier, déplacer, et la corbeille. Wine ne sait pas créer de lien : ils ne sont pas éprouvés ici.
method(string) dit(x: DateTime?) { return if (x == null) "null" else "${x}"; }
method(string) dit(x: int?) { return if (x == null) "null" else "${x}"; }
method(string) dit(x: string?) { return x ?? "null"; }
method(string) dit(x: int[]?) { return if (x == null) "null" else "${x}"; }
method(string) dit(x: string[]?) { return if (x == null) "null" else "${x}"; }
method(string[]) contenu(d: string) { return listAllFiles(d)!.map(f => f.substring(d.length + 1)); }

method main() {
    let d = createTempFolder()!;
    println("${folderExists(d)} ${d.contains("\\")} ${fullPath(d) != null} ${dit(listFolder(d))}");
    println("${createFolder(d + "/a/b\\c")} ${createFolder(d + "/a/été 🐎")} ${createFolder("")} ${createFolder("a\0b")}");
    for (let f in ["a/un.txt", "a/b/deux.txt", "a/b/c/trois.txt", "a/été 🐎/quatre.txt"]) { println(writeFile("${d}/${f}", f)); }
    println(dit(listFolder(d + "/a")));
    println(contenu(d + "/a"));
    println("${dit(readFile(d + "/a/B/DEUX.txt"))} ${dit(readFile("${d}\\a\\un.txt"))} ${dit(readFile(d + "/a"))} ${dit(readFile(d + "/absent"))}");
    println("${fileExists(d + "/a")} ${folderExists(d + "/a/")} ${dit(fileSize(d + "/a/un.txt"))} ${dit(fileSize(d + "/a"))}");

    // Un même dossier, écrit de deux façons, n'a qu'un chemin complet.
    println(fullPath(d + "/a/b/../UN.TXT") == dit(fullPath(d + "\\a\\un.txt")));
    println("${fullPath(d + "/a/un.txt")!.endsWith("/a/un.txt")} ${dit(fullPath(d + "/absent"))}");

    println("${copyFolder(d + "/a", d + "/copie")} ${copyFolder(d + "/a", d + "/copie")} ${copyFolder(d + "/a", d + "/a/b/dedans")} ${copyFolder(d + "/absent", d + "/x")}");
    println("${contenu(d + "/copie") == contenu(d + "/a")} ${folderExists(d + "/a/b/dedans")} ${folderExists(d + "/x")}");
    println("${moveFolder(d + "/copie", d + "/ailleurs")} ${folderExists(d + "/copie")} ${contenu(d + "/ailleurs").length}");
    println("${moveFolder(d + "/a/un.txt", d + "/x")} ${moveFile(d + "/a/b", d + "/x")} ${moveFolder(d + "/ailleurs", d + "/a")}");

    // Un fichier protégé contre l'écriture s'efface, comme sous Linux.
    println("${dit(runProgram("attrib", ["+r", d + "\\ailleurs\\un.txt"]))} ${writeFile(d + "/ailleurs/un.txt", "x")} ${deleteFile(d + "/ailleurs/un.txt")}");
    println("${deleteFolder(d + "/ailleurs")} ${deleteWholeFolder(d + "/ailleurs/")} ${folderExists(d + "/ailleurs")} ${deleteWholeFolder(d + "/ailleurs")}");

    // Ce qui emporterait tout est refusé.
    for (let trop in ["C:/", "C:", "/", ".", "..", "", "C:/windows/..", getEnv("HOME")!, getEnv("HOME")! + "/..", getEnv("HOME")!.toUpper()]) {
        if (deleteWholeFolder(trop)) { println("effacé : ${trop}"); }
    }
    println(folderExists(getEnv("HOME")!));

    // Au-delà de 260 lettres.
    var loin = d;
    for (let i in 1..12) { loin += "/un dossier au nom assez long ${i}"; }
    println("${loin.length > 380} ${createFolder(loin)} ${writeFile(loin + "/x.txt", "loin")} ${dit(readFile(loin + "/x.txt"))} ${dit(listFolder(loin))}");
    println("${copyFile(loin + "/x.txt", d + "/près.txt")} ${dit(readFile(d + "/près.txt"))}");
    println("${listAllFiles(d + "/un dossier au nom assez long 1")!.length} ${deleteWholeFolder(d + "/un dossier au nom assez long 1")}");

    // Remplacer, sans qu'il manque jamais.
    writeFile(d + "/neuf", "neuf");
    println("${replaceFile(d + "/neuf", d + "/près.txt")} ${dit(readFile(d + "/près.txt"))} ${fileExists(d + "/neuf")} ${replaceFile(d + "/a", d + "/près.txt")}");
    println("${moveFile(d + "/près.txt", d + "/a/un.txt")} ${moveFile(d + "/près.txt", d + "/a/cinq.txt")} ${dit(readFile(d + "/a/cinq.txt"))}");
    println("${appendFile(d + "/a/cinq.txt", " et vieux")} ${dit(readFile(d + "/a/cinq.txt"))} ${dit(readBytes(d + "/a/cinq.txt", 5, 3))}");
    println("${makeExecutable(d + "/a/cinq.txt")} ${makeExecutable(d + "/a")}");
    writeFile(d + "/a/Lance.CMD", "@exit 3");
    println("${isExecutable(d + "/a/Lance.CMD")} ${isExecutable(d + "/a/cinq.txt")} ${isExecutable(d + "/a")} ${isExecutable("x.exe")} ${isLink(d + "/a")} ${isLink(d + "/absent")}");
    for (let quand in [date(2024, 7, 14, 15, 30, 12), date(2020, 1, 2, 3, 4, 5), date(1965, 8, 9)]) {
        println("${setFileDate(d + "/a/cinq.txt", quand)} ${dit(fileDate(d + "/a/cinq.txt"))}");
    }
    println("${setFileDate(d + "/a", date(2019, 5, 6))} ${dit(fileDate(d + "/a"))} ${setFileDate(d + "/absent", now())} ${setFileDate(d + "/a", date(1500, 1, 1))}");

    println(deleteWholeFolder(d + "/a"));
}
