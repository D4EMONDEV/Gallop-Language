// La boîte de dialogue où l'on écrit une opération.
import elements;
import elements.graphiques;
import modele;
import montants;

// Ce que l'utilisateur vient de décider.
enum Decision { Rien, Fermer, Garder, Supprimer }

class Formulaire {
    let operation: Operation?;          // celle que l'on modifie ; null pour une nouvelle
    let repere: DateTime;               // aujourd'hui
    var estRevenu: bool = false;
    var jour: string;
    var montant: string = "";
    var libelle: string = "";
    var categorie: string = "";
    var chaqueMois: bool = false;
    private var estChoisie: bool = false;   // la catégorie vient d'un clic : ne plus la deviner
    private var estOuvert: bool = false;    // le montant a déjà reçu le curseur
    private var erreur: string = "";

    method(Decision) dessine(page: Page, b: Budget) {
        let w = page.w;
        let largeur = 520;
        let interieur = largeur - 56;
        // La même hauteur pour une dépense et pour un revenu : la boîte ne saute pas quand on passe de l'une à l'autre.
        let pastilles = [true, false].map(r => page.hauteurPastilles(interieur, nomsDe(b, r))).max()!;
        let hauteur = 414 + pastilles;
        let z = zone((w.width - largeur) / 2, max(8, (w.height - hauteur) / 2), largeur, hauteur);
        w.rect(0, 0, w.width, w.height, rgb(20, 24, 34, 110));
        page.carte(z);
        let x = z.x + 28;
        var y = z.y + 22;
        w.text(x, y, if (operation == null) "Nouvelle opération" else "Modifier l'opération", 22, encre());

        y += 44;
        let genre = page.onglets(x, y, 34, ["Dépense", "Revenu"], if (estRevenu) 1 else 0);
        if ((genre == 1) != estRevenu) { estRevenu = genre == 1; categorie = ""; estChoisie = false; estOuvert = false; }
        let noms = nomsDe(b, estRevenu);
        let couleurs = b.categories.filter(c => c.estRevenu == estRevenu).map(c => teinte(c.couleur));

        y += 50;
        w.text(x, y, "Date", 14, encrePale());
        w.text(x + 222, y, "Montant", 14, encrePale());
        jour = page.champ(x, y + 20, 130, jour, "24/12/2026");
        let lue = lisJour(jour, repere);
        if (page.bouton(zone(x + 136, y + 20, 30, 36), "−", Style.Simple) && lue != null) { jour = lue.addDays(-1).jourComplet(); }
        if (page.bouton(zone(x + 170, y + 20, 30, 36), "+", Style.Simple) && lue != null) { jour = lue.addDays(1).jourComplet(); }
        if (!estOuvert) { w.focusField(x + 222, y + 20); estOuvert = true; }
        montant = page.champ(x + 222, y + 20, 160, montant, "0,00");
        w.text(x + 392, y + 26, "€", 20, encrePale());
        if (lue != null) { w.text(x, y + 60, "${JOURS[lue.weekday - 1]} ${lue.day} ${MOIS[lue.month - 1].toLower()} ${lue.year}", 13, encrePale()); }

        y += 88;
        w.text(x, y, "Libellé", 14, encrePale());
        let avant = libelle;
        libelle = page.champ(x, y + 20, interieur, libelle, if (estRevenu) "Salaire de décembre" else "Marché, loyer, cinéma...");
        if (libelle != avant && !estChoisie) {      // la même catégorie que la dernière fois
            let devinee = b.devine(libelle) ?? "";
            categorie = if (noms.contains(devinee)) devinee else "";
        }

        y += 72;
        w.text(x, y, "Catégorie", 14, encrePale());
        let rang = page.pastilles(x, y + 22, interieur, noms, couleurs, noms.indexOf(categorie) ?? -1);
        if (rang >= 0 && noms[rang] != categorie) { categorie = noms[rang]; estChoisie = true; }

        y += 38 + pastilles;
        chaqueMois = page.caseACocher(x, y, "Revient chaque mois", chaqueMois);
        if (erreur != "") { w.text(x + 210, y + 2, w.coupe(erreur, 15, interieur - 210), 15, alerte()); }

        y = z.bas() - 60;
        let droite = z.droite() - 28;
        let veutGarder = page.bouton(zone(droite - 130, y, 130, 38), "Enregistrer", Style.Plein) || w.wasPressed(Key.Enter);
        let veutFermer = page.bouton(zone(droite - 236, y, 98, 38), "Annuler", Style.Simple) || w.wasPressed(Key.Escape);
        if (operation != null && page.bouton(zone(x, y, 110, 38), "Supprimer", Style.Danger)) { return Decision.Supprimer; }
        if (veutFermer) { return Decision.Fermer; }
        if (veutGarder) {
            erreur = probleme();
            if (erreur == "") { return Decision.Garder; }
        }
        return Decision.Rien;
    }

    private method(string[]) nomsDe(b: Budget, estRevenu: bool) {
        return b.categories.filter(c => c.estRevenu == estRevenu).map(c => c.nom);
    }

    // Ce qui empêche d'enregistrer ; vide si tout va bien.
    method(string) probleme() {
        let centimes = lisMontant(montant);
        if (lisJour(jour, repere) == null) { return "Cette date n'existe pas."; }
        if (montant.trim() == "") { return "Quel montant ?"; }
        if (centimes == null) { return "Ce montant n'est pas un nombre."; }
        if (centimes == 0) { return "Le montant est de zéro."; }
        if (categorie == "") { return "Choisissez une catégorie."; }
        return "";
    }

    // L'opération écrite, quand probleme() n'a rien trouvé.
    method(Operation) resultat() {
        let quand = lisJour(jour, repere)!;
        let centimes = abs(lisMontant(montant)!);
        return Operation {
            jour: quand, libelle: if (libelle.trim() == "") categorie else libelle.trim(), categorie: categorie,
            centimes: if (estRevenu) centimes else -centimes, chaqueMois: if (chaqueMois) operation?.chaqueMois ?? quand.day else null
        };
    }
}

// Pour une nouvelle opération : aujourd'hui, ou le premier jour du mois que l'on regarde s'il est passé ou à venir.
method(Formulaire) nouvelle(mois: DateTime, jour: DateTime) {
    return Formulaire { operation: null, repere: jour, jour: (if (jour.debutDuMois() == mois.debutDuMois()) jour else mois).jourComplet() };
}

method(Formulaire) modification(o: Operation, jour: DateTime) {
    return Formulaire {
        operation: o, repere: jour, estRevenu: o.centimes > 0, jour: o.jour.jourComplet(), montant: nombre(abs(o.centimes)), libelle: o.libelle,
        categorie: o.categorie, chaqueMois: o.chaqueMois != null
    };
}
