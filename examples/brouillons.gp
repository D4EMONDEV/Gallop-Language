// Des fichiers temporaires qui s'effacent dès qu'ils ne servent plus, sans attendre la fin du programme, où createTempFolder
// ferait le ménage lui-même. Montre les destructeurs : le ménage est écrit une seule fois,
// et se fait quelle que soit la façon dont on quitte la méthode.

class Dossier {
    let chemin: string;

    constructor() {
        chemin = createTempFolder()!; // null si le disque refuse
        println("+ un dossier");
    }

    destructor() {
        println("- le dossier, ${if (deleteFolder(chemin)) "vide" else "encore plein !"}");
    }
}

class Brouillon {
    private let dossier: Dossier; // gardé en vie : il ne peut pas disparaître avant ses fichiers
    let nom: string;

    constructor(dossier: Dossier, nom: string, texte: string) {
        this.dossier = dossier;
        this.nom = nom;
        writeFile(chemin(), texte);
        println("+ ${nom}");
    }

    destructor() {
        deleteFile(chemin());
        println("- ${nom}");
    }

    method(string) chemin() { return "${dossier.chemin}/${nom}"; }
    method(int) mots() {
        let texte = readFile(chemin());
        return if (texte == null) 0 else texte.split(" ").length;
    }
}

method(string) compare(premier: string, second: string) {
    let dossier = Dossier();
    let a = Brouillon(dossier, "a.txt", premier);
    if (a.mots() < 2) { return "trop court pour comparer"; } // a.txt et le dossier s'effacent ici aussi
    let b = Brouillon(dossier, "b.txt", second);
    return if (a.mots() > b.mots()) "le premier est plus long" else "le second est au moins aussi long";
}

method main() {
    println("= " + compare("le chat dort", "il pleut"));
    println("");
    println("= " + compare("bonjour", "il pleut"));
    println("");

    let dossier = Dossier();
    var note: Brouillon? = Brouillon(dossier, "note.txt", "acheter du pain");
    println("on jette la note");
    note = null; // personne d'autre ne l'utilise : elle disparaît aussitôt
    println("fin du programme");
}
