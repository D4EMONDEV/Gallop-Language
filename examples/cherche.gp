// Cherche un mot dans tous les fichiers d'un dossier. Plusieurs tâches lisent les fichiers pendant que le programme affiche ce
// qu'elles trouvent ; après vingt lignes, il leur demande de s'arrêter.
// usage : gallop run examples/cherche.gp mot dossier

let LECTEURS = 4;
let ASSEZ = 20;

struct Trouvaille { fichier: string; ligne: int; texte: string; }

// Envoie dans le canal chaque fichier de ce dossier, et de ceux qu'il contient.
method parcourt(dossier: string, fichiers: Channel<string>) {
    for (let nom in listFolder(dossier) ?? []) {
        if (nom.startsWith(".")) { continue; }
        let chemin = "${dossier}/${nom}";
        if (folderExists(chemin)) { parcourt(chemin, fichiers); } else { fichiers.send(chemin); }
    }
}

// Lit les fichiers du premier canal, et envoie dans le second chaque ligne qui contient ce mot. Renvoie le nombre de fichiers lus.
method(int) lit(mot: string, fichiers: Channel<string>, trouvailles: Channel<Trouvaille>) {
    var lus = 0;
    for (let f in fichiers) {
        for (let i, texte in readLines(f) ?? []) {
            if (texte.contains(mot)) { trouvailles.send(Trouvaille { fichier: f, ligne: i + 1, texte: texte.trim() }); }
        }
        lus++;
    }
    return lus;
}

method main(args: string[]) {
    if (args.length != 2) { println("usage : cherche.gp mot dossier"); return; }
    let mot = args[0];
    let dossier = args[1];

    let fichiers = Channel<string>(100);        // au plus cent noms d'avance
    let trouvailles = Channel<Trouvaille>(100);
    let guide = start(() => {
        parcourt(dossier, fichiers);
        fichiers.close();                       // les lecteurs s'arrêteront après le dernier
    });
    let lecteurs: Task<int>[] = [];
    for (let i in 1..LECTEURS) { lecteurs.push(start(() => lit(mot, fichiers, trouvailles))); }
    let chef = start(() => {
        let lus = lecteurs.map(l => l.wait()).sum();
        trouvailles.close();                    // plus personne n'enverra rien
        return lus;
    });

    var total = 0;
    for (let t in trouvailles) {
        total++;
        println("${t.fichier}:${t.ligne} : ${if (t.texte.length > 80) t.texte.substring(0, 80) + "..." else t.texte}");
        if (total == ASSEZ) { break; }
    }
    if (total < ASSEZ) {
        println("${total} lignes dans ${chef.wait()} fichiers");
    } else {
        for (let l in lecteurs) { l.cancel(); }
        guide.cancel();
        chef.cancel();
        println("... et peut-être d'autres");
    }
}
