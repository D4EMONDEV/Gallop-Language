// La boîte de dialogue où l'on écrit une opération.
import dates;
import elements;
import elements.charts;
import french;
import modele;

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
        let w = page.window;
        let largeur = 520;
        let interieur = largeur - 56;
        // La même hauteur pour une dépense et pour un revenu : la boîte ne saute pas quand on passe de l'une à l'autre.
        let pastilles = [true, false].map(r => page.chipsHeight(interieur, nomsDe(b, r))).max()!;
        let hauteur = 414 + pastilles;
        let z = area((w.width - largeur) / 2, max(8, (w.height - hauteur) / 2), largeur, hauteur);
        w.rect(0, 0, w.width, w.height, rgb(20, 24, 34, 110));
        page.card(z);
        let x = z.x + 28;
        var y = z.y + 22;
        w.text(x, y, if (operation == null) "Nouvelle opération" else "Modifier l'opération", 22, ink());

        y += 44;
        let genre = page.tabs(x, y, 34, ["Dépense", "Revenu"], if (estRevenu) 1 else 0);
        if ((genre == 1) != estRevenu) { estRevenu = genre == 1; categorie = ""; estChoisie = false; estOuvert = false; }
        let noms = nomsDe(b, estRevenu);
        let couleurs = b.categories.filter(c => c.estRevenu == estRevenu).map(c => chartColor(c.couleur));

        y += 50;
        w.text(x, y, "Date", 14, paleInk());
        w.text(x + 222, y, "Montant", 14, paleInk());
        jour = page.field(x, y + 20, 130, jour, "24/12/2026");
        let lue = parseDate(jour, repere);
        if (page.button(area(x + 136, y + 20, 30, 36), "−", Style.Plain) && lue != null) { jour = lue.addDays(-1).shortDate(); }
        if (page.button(area(x + 170, y + 20, 30, 36), "+", Style.Plain) && lue != null) { jour = lue.addDays(1).shortDate(); }
        if (!estOuvert) { w.focusField(x + 222, y + 20); estOuvert = true; }
        montant = page.field(x + 222, y + 20, 160, montant, "0,00");
        w.text(x + 392, y + 26, "€", 20, paleInk());
        if (lue != null) { w.text(x, y + 60, "${lue.dayName()} ${lue.longDate()}", 13, paleInk()); }

        y += 88;
        w.text(x, y, "Libellé", 14, paleInk());
        let avant = libelle;
        libelle = page.field(x, y + 20, interieur, libelle, if (estRevenu) "Salaire de décembre" else "Marché, loyer, cinéma...");
        if (libelle != avant && !estChoisie) {      // la même catégorie que la dernière fois
            let devinee = b.devine(libelle) ?? "";
            categorie = if (noms.contains(devinee)) devinee else "";
        }

        y += 72;
        w.text(x, y, "Catégorie", 14, paleInk());
        let rang = page.chips(x, y + 22, interieur, noms, couleurs, noms.indexOf(categorie) ?? -1);
        if (rang >= 0 && noms[rang] != categorie) { categorie = noms[rang]; estChoisie = true; }

        y += 38 + pastilles;
        chaqueMois = page.checkBox(x, y, "Revient chaque mois", chaqueMois);
        if (erreur != "") { w.text(x + 210, y + 2, w.fitText(erreur, 15, interieur - 210), 15, danger()); }

        y = z.bottom() - 60;
        let droite = z.right() - 28;
        let veutGarder = page.button(area(droite - 130, y, 130, 38), "Enregistrer", Style.Strong) || w.wasPressed(Key.Enter);
        let veutFermer = page.button(area(droite - 236, y, 98, 38), "Annuler", Style.Plain) || w.wasPressed(Key.Escape);
        if (operation != null && page.button(area(x, y, 110, 38), "Supprimer", Style.Danger)) { return Decision.Supprimer; }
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
        let centimes = parseEuros(montant);
        if (parseDate(jour, repere) == null) { return "Cette date n'existe pas."; }
        if (montant.trim() == "") { return "Quel montant ?"; }
        if (centimes == null) { return "Ce montant n'est pas un nombre."; }
        if (centimes == 0) { return "Le montant est de zéro."; }
        if (categorie == "") { return "Choisissez une catégorie."; }
        return "";
    }

    // L'opération écrite, quand probleme() n'a rien trouvé.
    method(Operation) resultat() {
        let quand = parseDate(jour, repere)!;
        let centimes = abs(parseEuros(montant)!);
        return Operation {
            jour: quand, libelle: if (libelle.trim() == "") categorie else libelle.trim(), categorie: categorie,
            centimes: if (estRevenu) centimes else -centimes, chaqueMois: if (chaqueMois) operation?.chaqueMois ?? quand.day else null
        };
    }
}

// Pour une nouvelle opération : aujourd'hui, ou le premier jour du mois que l'on regarde s'il est passé ou à venir.
method(Formulaire) nouvelle(mois: DateTime, jour: DateTime) {
    return Formulaire { operation: null, repere: jour, jour: (if (jour.debutDuMois() == mois.debutDuMois()) jour else mois).shortDate() };
}

method(Formulaire) modification(o: Operation, jour: DateTime) {
    return Formulaire {
        operation: o, repere: jour, estRevenu: o.centimes > 0, jour: o.jour.shortDate(), montant: amount(abs(o.centimes)), libelle: o.libelle,
        categorie: o.categorie, chaqueMois: o.chaqueMois != null
    };
}
