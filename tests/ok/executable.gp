// makeExecutable(chemin) : ce fichier devient un programme que l'on peut lancer.
method main() {
    let dossier = createTempFolder()!;
    let chemin = "${dossier}/salue";
    writeFile(chemin, "#!/bin/sh\necho \"bonjour $1\"\n");
    println(runProgram("test", ["-x", chemin]) ?? -1);
    println(makeExecutable(chemin));
    println(runProgram(chemin, ["Zoé"]) ?? -1);
    println(makeExecutable(chemin));
    println("${makeExecutable(dossier)} ${makeExecutable(chemin + "/absent")} ${makeExecutable("")}");
    println("${deleteFile(chemin)} ${deleteFolder(dossier)}");
}
