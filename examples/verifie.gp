// Lance les commandes d'un fichier, une par ligne, et dit lesquelles échouent :
//   gallop run examples/verifie.gp commandes.txt

method(int) main(args: string[]) {
    let lignes = if (args.length == 1) readLines(args[0]) else null;
    if (lignes == null) {
        eprintln("Usage : gallop run examples/verifie.gp commandes.txt");
        return 1;
    }
    let choisi = getEnv("SHELL");
    let shell = if (choisi != null) choisi else "sh";
    let echecs: string[] = [];
    for (let ligne in lignes) {
        if (ligne.trim() == "") { continue; }
        println("> ${ligne}");
        let code = runProgram(shell, ["-c", ligne]);
        if (code == null) {
            eprintln("Impossible de lancer « ${shell} »");
            return 1;
        }
        if (code != 0) { echecs.push("${ligne} (code ${code})"); }
    }
    for (let echec in echecs) { eprintln("Échec : ${echec}"); }
    return if (echecs.length > 0) 1 else 0;
}
