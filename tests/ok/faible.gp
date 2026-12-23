// Références faibles : elles ne gardent pas l'objet en vie et deviennent null.
class Dossier {
    let nom: string;
    weak var parent: Dossier?;
    var enfant: Dossier?;

    method ajoute(d: Dossier) {
        d.parent = this;
        enfant = d;
    }

    method(string) chemin() {
        let p = parent;
        if (p != null) {
            return p.chemin() + "/" + nom;
        }
        return nom;
    }
}

method(Dossier) orphelin() {
    let racine = Dossier { nom: "racine" };
    let fils = Dossier { nom: "fils" };
    racine.ajoute(fils);
    println(fils.chemin());
    return fils;
}

method main() {
    let f = orphelin();
    println("${f.chemin()} ${f.parent == null}");

    weak var w = f;
    println("${w == f} ${w!.nom}");

    var d: Dossier? = Dossier { nom: "temporaire" };
    w = d;
    println("${w!.nom}");
    d = null;
    println("${w == null}");

    let perdu = Dossier { nom: "x", parent: Dossier { nom: "y" } };
    println("${perdu.parent == null}");

    // Un cycle dont un côté est faible se libère.
    let a = Dossier { nom: "a" };
    a.parent = a;
    println("${a.parent!.parent!.nom}");
}
