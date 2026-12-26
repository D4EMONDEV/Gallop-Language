// Effacer, copier, déplacer et parcourir un dossier entier, sans jamais suivre un lien ni écraser quoi que ce soit.
method(int?) sh(d: string, commande: string) { return runProgram("sh", ["-c", "cd \"$1\" && ${commande}", "sh", d]); }

method main() {
    let d = createTempFolder()!;
    sh(d, "mkdir -p a/b/c a/vide dehors; echo un > a/un.txt; echo deux > a/b/deux; echo trois > a/b/c/trois; echo garde > dehors/garde");
    sh(d, "ln -s ../../dehors a/b/lien; ln -s un.txt a/lien; ln -s nulle a/mort; chmod 600 a/un.txt; chmod 750 a/b; touch -d '2020-01-02 03:04:05' a/un.txt a/b");
    let court = (chemins: string[]?) => (chemins ?? ["illisible"]).map(c => c.replace(d, "D")).join(" ");
    println(court(listAllFiles("${d}/a")));
    println(court(listAllFiles("${d}/a/b/")));
    println("[${court(listAllFiles("${d}/a/vide"))}] ${court(listAllFiles("${d}/absent"))} ${court(listAllFiles("${d}/a/un.txt"))}");

    println("copier : ${copyFolder("${d}/a", "${d}/z")}");
    println("  pareil : ${sh(d, "diff -r --no-dereference a z && [ \"$(stat -c '%a %Y' a a/b a/un.txt)\" = \"$(stat -c '%a %Y' z z/b z/un.txt)\" ]") == 0}");
    println("  jamais par-dessus : ${copyFolder("${d}/a", "${d}/z")}, ni dans lui-même : ${copyFolder("${d}/a", "${d}/a/b/y")} ${folderExists("${d}/a/b/y")}");
    println("  ni un fichier : ${copyFolder("${d}/a/un.txt", "${d}/y")}, ni nulle part : ${copyFolder("${d}/a", "${d}/nulle/part")}");
    sh(d, "mkfifo a/b/tube");
    println("  un tube ne se copie pas : ${copyFolder("${d}/a", "${d}/y")}, et rien ne reste : ${folderExists("${d}/y")}");

    println("déplacer : ${moveFolder("${d}/z", "${d}/w")} ${folderExists("${d}/z")} ${readFile("${d}/w/b/c/trois") ?? "perdu"}");
    println("  jamais par-dessus : ${moveFolder("${d}/w", "${d}/a/vide")}, ni dans lui-même : ${moveFolder("${d}/w", "${d}/w/b/w")}");
    println("  ni un fichier : ${moveFolder("${d}/a/un.txt", "${d}/y")} ; ni un dossier par moveFile : ${moveFile("${d}/w", "${d}/y")}");

    println("effacer : prudent ${deleteFolder("${d}/w")}, entier ${deleteWholeFolder("${d}/w")} ${folderExists("${d}/w")}");
    println("  un lien : ${deleteWholeFolder("${d}/a/b/lien")} ${deleteWholeFolder("${d}/a/b/lien/")}, un fichier : ${deleteWholeFolder("${d}/a/un.txt")}, rien : ${deleteWholeFolder("${d}/absent")}");
    println("  sans nom : ${deleteWholeFolder("")} ${deleteWholeFolder("${d}/a/.")} ${deleteWholeFolder("${d}/a/b/..")} ${fileExists("${d}/a/un.txt")}");
    println("  avec un « / » à la fin : ${deleteWholeFolder("${d}/a/")}, et ce que désignait un lien est là : ${fileExists("${d}/dehors/garde")}");

    // D'un disque à l'autre : /dev/shm en est un, presque partout. Même protégé, l'original s'efface une fois copié.
    let ailleurs = "${if (folderExists("/dev/shm")) "/dev/shm" else d}/gallop-essai-${random(100000..999999)}";
    sh(d, "mkdir -p v/protégé; echo 5 > v/protégé/cinq; ln -s cinq v/protégé/lien; cp -r v témoin; chmod 555 v/protégé");
    println("ailleurs : ${moveFolder("${d}/v", ailleurs)} ${folderExists("${d}/v")}, pareil : ${sh(d, "diff -r --no-dereference témoin '${ailleurs}'") == 0}");
    println("  et retour : ${moveFolder(ailleurs, "${d}/v")} ${folderExists(ailleurs)} ${readFile("${d}/v/protégé/lien")!.trim()}");

    // Un dossier que l'on n'a pas le droit d'ouvrir s'efface s'il est vide ; sinon, il reste, et lui seul.
    sh(d, "mkdir -p w/vide w/plein x/vide; echo 7 > w/plein/sept; echo 8 > w/huit; chmod 0 w/vide w/plein x/vide");
    println("interdits : ${deleteWholeFolder("${d}/x")} ${deleteWholeFolder("${d}/w")} ${listFolder("${d}/w")!}");
    sh(d, "chmod 700 w/plein");
    println("  et permis : ${deleteWholeFolder("${d}/w")}");

    // Très profond : le chemin entier serait refusé par le système.
    var moitié = "";
    for (let i in 1..60) { moitié += "/dossier-au-nom-plutot-long-pour-faire"; }
    createFolder("${d}/p${moitié}");
    createFolder("${d}/r${moitié}");
    writeFile("${d}/r${moitié}/fond", "au fond");
    moveFolder("${d}/r", "${d}/p${moitié}/suite");
    println("profond : ${listAllFiles("${d}/p")!.length} ${copyFolder("${d}/p", "${d}/q")} ${deleteWholeFolder("${d}/p")} ${listAllFiles("${d}/q")!.length} ${deleteWholeFolder("${d}/q")}");
}
