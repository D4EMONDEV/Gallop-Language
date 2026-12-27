// Compte les lignes, les mots et les caractères des fichiers donnés au lancement :
//   gallop run examples/fichiers.gp README.md docs/decisions.md

struct Mesure {
    nom: string;
    lignes: int;
    mots: int;
    caracteres: int;
}

method(Mesure?) mesure(chemin: string) {
    let texte = readFile(chemin);
    let lignes = readLines(chemin);
    if (texte == null || lignes == null) { return null; }

    var mots = 0;
    for (let ligne in lignes) {
        mots += ligne.split(" ").filter(mot => mot.trim() != "").length;
    }
    return Mesure { nom: chemin, lignes: lignes.length, mots: mots, caracteres: texte.length };
}

method(int) main(args: string[]) {
    if (args.length == 0) {
        eprintln("Usage : gallop run examples/fichiers.gp fichier...");
        return 1;
    }

    let mesures: Mesure[] = [];
    for (let chemin in args) {
        let m = mesure(chemin);
        if (m == null) { eprintln("Impossible de lire « ${chemin} »"); }
        else { mesures.push(m); }
    }

    mesures.sortDownBy(m => m.lignes); // le plus long d'abord
    for (let m in mesures) {
        println("${m.nom} : ${m.lignes} lignes, ${m.mots} mots, ${m.caracteres} caractères");
    }
    return args.length - mesures.length;
}
