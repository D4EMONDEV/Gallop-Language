// L'annuaire d'une petite entreprise, où presque tout peut manquer. Montre ce que l'on fait d'une valeur qui est
// peut-être null : « ?? » en donne une autre, « ?. » continue ou change quelque chose seulement si elle existe, « ??= » remplit la place vide.

class Personne {
    let nom: string;
    var ville: string?;
    var bureau: Bureau?;
    weak var chef: Personne?;       // ne garde pas son chef en vie

    method(string) salue() { return "Bonjour, ici ${nom}."; }
}

struct Bureau {
    etage: int;
    poste: int?;                    // son numéro de téléphone, s'il en a un

    method(string) toString() { return if (etage == 0) "rez-de-chaussée" else "étage ${etage}"; }
}

class Annuaire {
    let gens: Personne[string] = [];
    private var resume: string?;    // calculé une seule fois, quand on en a besoin

    method ajoute(p: Personne) {
        gens[p.nom] = p;
        resume = null;
    }

    // Ne fait rien si l'on ne connaît pas cette personne.
    method demenage(nom: string, ville: string) { gens[nom]?.ville = ville; }

    method fiche(nom: string) {
        let p = gens[nom];                                              // Personne?
        println(nom);
        println("  ville  : ${p?.ville ?? "inconnue"}");
        println("  bureau : ${p?.bureau?.toString() ?? "aucun"}");
        // Son poste, sinon celui de son chef, sinon celui de l'accueil.
        println("  poste  : ${p?.bureau?.poste ?? p?.chef?.bureau?.poste ?? 100}");
        println("  chef   : ${p?.chef?.nom ?? "personne"}");
        println("  répond : ${p?.salue() ?? "(pas de réponse)"}");
    }

    // Les noms de chaque ville.
    method(string[][string]) parVille() {
        let villes: string[][string] = [];
        for (let nom, p in gens) {
            let ville = p.ville ?? "ailleurs";
            villes[ville] ??= [];                                       // la première fois que l'on voit cette ville
            villes[ville]?.push(nom);
        }
        return villes;
    }

    method(string) bilan() {
        resume ??= calcule();
        return resume ?? "";
    }

    private method(string) calcule() {
        println("(je compte...)");
        let joignables = gens.values().filter(p => p.bureau?.poste != null);
        return "${gens.length} personnes, dont ${joignables.length} avec un téléphone";
    }
}

method main() {
    let annuaire = Annuaire { };
    let zoe = Personne { nom: "Zoé", ville: "Lyon", bureau: Bureau { etage: 3, poste: 301 } };
    annuaire.ajoute(zoe);
    annuaire.ajoute(Personne { nom: "Luc", ville: "Lyon", bureau: Bureau { etage: 0 }, chef: zoe });
    annuaire.ajoute(Personne { nom: "Ana", chef: annuaire.gens["Luc"] });

    for (let nom in ["Zoé", "Luc", "Ana", "Max"]) { annuaire.fiche(nom); }

    annuaire.demenage("Luc", "Paris");
    annuaire.demenage("Max", "Nice");                                   // personne ne s'appelle Max
    for (let ville, noms in annuaire.parVille()) { println("${ville} : ${noms.join(", ")}"); }

    println(annuaire.bilan());
    println(annuaire.bilan());                                          // déjà calculé
}
