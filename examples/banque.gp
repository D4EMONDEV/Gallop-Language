// Des virements entre comptes. Montre « exception », « throw » et « try » : une opération impossible lance une erreur, et
// celui qui l'a demandée décide quoi en faire.

exception SoldeInsuffisant { compte: string; manque: int; }
exception CompteInconnu { nom: string; }
exception MontantInvalide {
    texte: string;
    method(string) toString() { return "« ${texte} » n'est pas un montant"; }
}

class Banque {
    private var soldes: int[string] = [];
    private var operations: int = 0;

    method ouvrir(nom: string, solde: int) { soldes[nom] = solde; }

    method(int) solde(nom: string) {
        let solde = soldes[nom];
        if (solde == null) { throw CompteInconnu { nom: nom }; }
        return solde;       // ici, il n'est plus null
    }

    private method changer(nom: string, somme: int) {
        let reste = solde(nom) + somme;
        if (reste < 0) { throw SoldeInsuffisant { compte: nom, manque: -reste }; }
        soldes[nom] = reste;
    }

    // Tout, ou rien : si le second compte n'existe pas, le premier est remboursé avant que l'erreur continue son chemin.
    method virer(de: string, vers: string, somme: int) {
        operations += 1;
        changer(de, -somme);
        try {
            changer(vers, somme);
        } catch (e) {
            changer(de, somme);
            throw e;
        }
    }

    method(string) toString() {
        return soldes.keys().map(nom => "${nom} ${soldes[nom] ?? 0}").join(", ") + " (${operations} opérations)";
    }
}

method(int) montant(texte: string) {
    let n = texte.toInt();
    if (n == null || n <= 0) { throw MontantInvalide { texte: texte }; }
    return n;
}

// Renvoie true si l'ordre « Zoé Max 30 » a été exécuté.
method(bool) executer(banque: Banque, ordre: string) {
    let mots = ordre.split(" ");
    printf("${ordre.alignLeft(16)} ");
    try {
        banque.virer(mots[0], mots[1], montant(mots[2]));
        println("fait");
        return true;
    } catch (e: SoldeInsuffisant) {
        println("refusé : il manque ${e.manque} à ${e.compte}");
    } catch (e: CompteInconnu) {
        println("refusé : ${e.nom} n'a pas de compte ici");
    } catch (e) {
        println("refusé : ${e}");
    }
    return false;
}

method main() {
    let banque = Banque { };
    banque.ouvrir("Zoé", 100);
    banque.ouvrir("Max", 20);
    let ordres = ["Zoé Max 30", "Max Zoé 80", "Zoé Luc 10", "Zoé Max dix", "Max Zoé 50"];
    let faits = ordres.filter(o => executer(banque, o)).length;
    println("${faits} ordres exécutés sur ${ordres.length}. ${banque}");
}
