// Contenu d'un dossier, création, déplacement et copie de fichiers.
method(string) chemin(a: string, b: string) { return "${a}/${b}"; }

method vider(dossier: string) {
    for (let nom in listFolder(dossier) ?? []) {
        let c = chemin(dossier, nom);
        if (folderExists(c)) { vider(c); } else { deleteFile(c); }
    }
    deleteFolder(dossier);
}

method main() {
    let base = createTempFolder();
    if (base == null) { return; }
    println(listFolder(base)!);
    let photos = chemin(base, "photos");
    println("${folderExists(photos)} ${createFolder(chemin(photos, "2026/été/"))} ${folderExists(photos)} ${fileExists(photos)}");
    println("${createFolder(photos)} ${createFolder(base + "//photos//2026")} ${createFolder("")} ${createFolder("a\0b")}");
    let chat = chemin(photos, "chat.txt");
    for (let nom in ["zèbre.txt", "chat.txt", "Âne.txt", ".caché", "10.txt", "9.txt"]) { writeFile(chemin(photos, nom), nom); }
    println(listFolder(photos)!);
    println(listFolder(photos + "/")!.filter(n => n.endsWith(".txt")).length);
    println("${listFolder(chat) == null} ${listFolder(chemin(base, "absent")) == null} ${listFolder("") == null} ${listFolder("/\0") == null}");
    println("${folderExists(chat)} ${folderExists("")} ${folderExists("/")} ${createFolder(chat)} ${createFolder(chemin(chat, "a"))}");

    // Copier
    let copie = chemin(photos, "copie.txt");
    println("${copyFile(chat, copie)} ${readFile(copie)!} ${readFile(chat)!}");
    println("${copyFile(chat, copie)} ${copyFile(chat, chat)} ${copyFile(photos, chemin(base, "x"))} ${copyFile("/absent", chemin(base, "x"))}");
    println("${copyFile(chat, chemin(base, "absent/x"))} ${fileExists(chemin(base, "x"))} ${copyFile(chat, "a\0")}");
    writeFile(copie, "");
    println("${copyFile(copie, chemin(base, "vide"))} ${readFile(chemin(base, "vide"))!.length}");
    let long = "é🐎\n".toUpper();
    let morceaux: string[] = [];
    for (let i in 0..<30000) { morceaux.push(long); }
    writeFile(copie, morceaux.join(""));
    println("${copyFile(copie, chemin(base, "long"))} ${readFile(copie)! == readFile(chemin(base, "long"))!}");

    // Déplacer
    let vieux = chemin(photos, "2026/vieux chat.txt");
    println("${moveFile(chat, vieux)} ${fileExists(chat)} ${readFile(vieux)!}");
    println("${moveFile(chat, copie)} ${moveFile(vieux, copie)} ${readFile(vieux)!} ${moveFile(vieux, vieux)} ${fileExists(vieux)}");
    println("${moveFile(photos, chemin(base, "images"))} ${moveFile(vieux, photos)} ${moveFile(vieux, chemin(base, "absent/x"))}");
    println("${fileExists(vieux)} ${moveFile(vieux, "\0")} ${moveFile("", vieux)}");

    let tmp = chemin(base, "neuf.tmp");
    writeFile(tmp, "neuf");
    println("${replaceFile(tmp, copie)} ${readFile(copie)!} ${fileExists(tmp)}");
    println("${replaceFile(tmp, copie)} ${replaceFile(photos, copie)} ${replaceFile(copie, photos)} ${replaceFile(copie, copie)} ${readFile(copie)!} ${replaceFile(photos, tmp)}");
    println("${replaceFile(copie, chemin(base, "absent/x"))} ${replaceFile(copie, tmp)} ${replaceFile(tmp, copie)} ${replaceFile(copie, "a\0")} ${fileExists(copie)}");
    println("${deleteFolder(photos)} ${deleteFile(photos)}");

    // Une copie garde la date de l'original
    runProgram("touch", ["-t", "200102030405.06", copie]);
    let datee = chemin(base, "datée");
    println("${copyFile(copie, datee)} ${runProgram("sh", ["-c", "[ ! \"$1\" -nt \"$2\" ] && [ ! \"$1\" -ot \"$2\" ]", "sh", copie, datee])!}");

    // Le vrai chemin, sans lien ni détour
    let vrai = fullPath(base)!;
    let lien = chemin(base, "lien");
    println("${runProgram("ln", ["-s", photos, lien])!} ${fullPath(lien) ?? "" == "${vrai}/photos"} ${fullPath("${lien}/2026/../.caché") ?? "" == "${vrai}/photos/.caché"}");
    println("${fullPath("${base}/absent") == null} ${fullPath("") == null} ${fullPath("a\0") == null} ${fullPath("/") ?? ""} ${(fullPath(".") ?? "").startsWith("/")}");
    deleteFile(lien);
    vider(base);
    println(folderExists(base));
}
