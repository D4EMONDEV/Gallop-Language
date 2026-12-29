// Le fichier où la maison est gardée.
import modele;
import paths;

// Un fichier que l'on ne peut pas lire, sans perdre ce qu'il contient.
exception FichierIllisible { message: string; }

class Fichier {
    let chemin: string?;                    // null : rien n'est gardé, pour l'exemple
    private var estCopie: bool = false;     // la version d'avant cette séance est déjà mise de côté
    private var connu: string? = null;      // ce qu'il contenait la dernière fois

    // La maison gardée, ou une feuille blanche s'il n'y en a pas encore.
    method(Maison) relis() {
        let chemin = this.chemin ?? return Maison { };
        if (!fileExists(chemin)) { return Maison { }; }
        connu = readFile(chemin);
        return lis(chemin);
    }
    // Une autre fenêtre l'a-t-elle modifié depuis ?
    method(bool) aChange() { return if (let chemin = this.chemin && let texte = readFile(chemin)) texte != (connu ?? "") else false; }

    method(string) ancien() { return "${chemin ?? ""}.ancien"; }
    // Celle d'avant la dernière séance ; null si elle ne se lit pas non plus.
    method(Maison?) relisAncien() {
        if (!fileExists(ancien())) { return null; }
        try { return lis(ancien()); } catch (e: FichierIllisible) { return null; }
    }
    // Range à côté un fichier illisible, sans rien perdre.
    method(bool) metsDeCote() {
        let chemin = this.chemin ?? "";
        for (let i in 1..1000) { if (moveFile(chemin, "${chemin}.illisible-${i}")) { return true; } }
        return false;
    }

    // Écrit tout, sans qu'il manque jamais un fichier entier, même si l'ordinateur s'éteint. Faux si c'est impossible.
    method(bool) garde(m: Maison) {
        let chemin = this.chemin ?? return true;
        createFolder(folderOf(chemin));
        if (!estCopie && fileExists(chemin)) { deleteFile(ancien()); copyFile(chemin, ancien()); }
        estCopie = true;
        let neuf = chemin + ".neuf";
        let texte = toJson(m, 1);
        if (!writeFile(neuf, texte) || !replaceFile(neuf, chemin)) { deleteFile(neuf); return false; }
        connu = texte;
        return true;
    }
}

method(Maison) lis(chemin: string) {
    let texte = readFile(chemin) ?? throw FichierIllisible { message: "${chemin} ne s'ouvre pas" };
    try {
        if ((parseJson(texte)["version"].toInt() ?? 0) > VERSION) { throw FichierIllisible { message: "${chemin} vient d'une version plus récente de Ma maison" }; }
        return fromJson<Maison>(texte);
    } catch (e: JsonError) { throw FichierIllisible { message: "${chemin}, ${e.message}" }; }
}

// Là où les applications rangent ce qui appartient à l'utilisateur.
method(string) fichierHabituel() { return "${dataFolder("maison")}/maison.json"; }
