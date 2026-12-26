// La corbeille du bureau : le fichier y va, et « info » dit d'où il vient. Le dossier personnel est ici un dossier provisoire.
method main(args: string[]) {
    if (args.length > 0) { if (args.length == 1) { jette(args[0]); } else { jetteAilleurs(args[0]); } return; }
    let d = createTempFolder()!;
    // Ce programme se relance lui-même : $PPID est son numéro.
    runProgram("sh", ["-c", "mkdir \"$1/moi\"; HOME=\"$1/moi\" XDG_DATA_HOME= /proc/$PPID/exe \"$1\"", "sh", d]);
    runProgram("sh", ["-c", "HOME=\"$1/moi\" XDG_DATA_HOME=\"$1/données\" /proc/$PPID/exe \"$1\" encore", "sh", d]);
    println(listAllFiles("${d}/moi/.local/share/Trash")!.map(f => f.substring(d.length + 1)).join("\n"));
    for (let nom in ["une photo.png", "café à 100%", "une photo.png.2"]) {
        let lignes = readLines("${d}/moi/.local/share/Trash/info/${nom}.trashinfo")!;
        println("${lignes[0]} ${lignes[1].replace(fullPath(d)!, "D")} ${lignes[2].startsWith("DeletionDate=20") && lignes[2].length == 32}");
    }
    println(readFile("${d}/moi/.local/share/Trash/files/une photo.png.2")!);
}

// La corbeille peut être hors du dossier personnel : il ne doit pas y aller pour autant.
method jetteAilleurs(d: string) {
    writeFile("${d}/moi/lettre.txt", "chère Zoé");
    println("ailleurs : ${moveToTrash("${d}/moi")} ${moveToTrash("${d}/moi/lettre.txt")} ${readFile("${d}/données/Trash/files/lettre.txt") ?? "perdue"}");
}

method jette(d: string) {
    let moi = "${d}/moi";
    createFolder("${d}/ici/café à 100%/dedans");
    writeFile("${d}/ici/café à 100%/dedans/a.txt", "a");
    writeFile("${d}/ici/une photo.png", "première");
    writeFile("${d}/dehors.txt", "dehors");
    runProgram("ln", ["-s", "../dehors.txt", "${d}/ici/lien"]);
    println("fichier ${moveToTrash("${d}/ici/une photo.png")} ${fileExists("${d}/ici/une photo.png")}");
    writeFile("${d}/ici/une photo.png", "seconde");
    println("du même nom ${moveToTrash("${d}/ici/une photo.png")}");
    println("dossier ${moveToTrash("${d}/ici/café à 100%/")} ${folderExists("${d}/ici/café à 100%")}");
    println("lien ${moveToTrash("${d}/ici/lien")} ${fileExists("${d}/dehors.txt")}");
    println("refus : ${moveToTrash("${d}/absent")} ${moveToTrash("")} ${moveToTrash("${d}/ici/..")} ${moveToTrash(moi)} ${moveToTrash("${moi}/.local/share")}");
    // Le dossier personnel, et ceux qui le contiennent, ne s'effacent pas non plus.
    println("${deleteWholeFolder(moi)} ${deleteWholeFolder("${moi}/")} ${deleteWholeFolder(d)} ${folderExists(moi)} ${folderExists("${d}/ici")}");
    println("long ${writeFile("${d}/ici/${"é".alignLeft(120, 'é')}", "x")} ${moveToTrash("${d}/ici/${"é".alignLeft(120, 'é')}")}");
}
