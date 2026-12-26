// Les trois écrans : un mois, une année, et les catégories.
import app;
import elements;
import elements.graphiques;
import formulaire;
import modele;
import montants;

private let HAUT = 80.0;        // sous la barre du haut
private let MARGE = 24.0;

// --- Un mois ---

class EcranMois {
    let operations: Liste = Liste { };
    let categories: Liste = Liste { estAuClavier: false };
    var cherche: string = "";
    private var choisie: Operation? = null;
    private var estAMontrer: bool = false;      // elle vient d'être écrite : la liste défile jusqu'à elle
    private var vu: string = "";                // le mois et la recherche de la dernière image

    // Choisit cette opération et la montre.
    method montre(o: Operation) { choisie = o; estAMontrer = true; cherche = ""; }

    method dessine(app: App) {
        let page = app.page;
        let w = page.w;
        let b = app.budget;
        cherche = page.champ(MARGE, HAUT, 616, cherche, "Chercher un libellé ou une catégorie");
        if (cherche != "" && page.bouton(zone(MARGE + 576, HAUT + 3, 34, 30), "×", Style.Simple)) { cherche = ""; }
        let trouvees = b.duMois(app.mois, cherche);
        let vue = "${app.mois} ${cherche}";
        if (vue != vu) { operations.remonte(); vu = vue; }

        let z = zone(MARGE, HAUT + 48, 616, w.height - HAUT - 72);
        page.carte(z);
        let rang = if (let voulue = choisie) trouvees.indexOf(voulue) ?? -1 else -1;
        if (estAMontrer && rang >= 0) { operations.choisis(rang, 44, z.hauteur - 12); } else { operations.choisi = rang; }
        estAMontrer = false;
        let estOuverte = operations.dessine(page, z.reduite(6), trouvees.length, 44, (c, i, place) => {
            let o = trouvees[i];
            let categorie = b.categorie(o.categorie);
            c.ecrisDans(place, 14, o.jour.jourCourt(), 15, encrePale());
            c.ecrisDans(zone(place.x, place.y, 312, place.hauteur), 74, o.libelle, 17, encre());
            if (o.chaqueMois != null) { c.ecrisDans(zone(place.x, place.y, 340, place.hauteur), 318, "↻", 16, encrePale()); }
            c.circle(352, place.y + place.hauteur / 2, 5, teinte(categorie?.couleur ?? 9));
            c.ecrisDans(zone(place.x, place.y, 480, place.hauteur), 364, o.categorie, 15, encrePale());
            c.ecrisADroite(place.droite() - 12, place.y + (place.hauteur - c.textHeight(17)) / 2, eurosSignes(o.centimes), 17, if (o.centimes > 0) teinte(2) else encre());
        });
        if (trouvees.length == 0) {
            w.ecrisAuCentre(zone(z.x, z.y, z.largeur, z.hauteur - 30), if (cherche != "") "Rien ne correspond à « ${w.coupe(cherche, 18, 300)} »." else "Aucune opération en ${app.mois.nomDuMois().toLower()}.", 18, encrePale());
            w.ecrisAuCentre(zone(z.x, z.y + 30, z.largeur, z.hauteur - 30), "Ctrl+N pour en ajouter une", 15, encrePale());
        }
        let o = if (operations.choisi >= 0) trouvees[operations.choisi] else null;
        choisie = o;
        if (o != null) {
            w.text(MARGE + 8, w.height - 20, "Entrée ou double clic pour modifier, Suppr pour supprimer", 13, encrePale());
            if (estOuverte) { app.formulaire = modification(o, app.calendrier()); }
            else if (page.touche(Key.Delete)) { app.supprime(o); }
        }

        dessineResume(app, zone(664, HAUT, 312, 158));
        dessineParts(app, zone(664, HAUT + 172, 312, w.height - HAUT - 196));
    }

    private method dessineResume(app: App, z: Zone) {
        let w = app.page.w;
        let b = app.budget;
        let toutes = b.duMois(app.mois, "");
        let gagne = b.revenus(toutes);
        let depense = b.depenses(toutes);
        app.page.carte(z);
        ligneResume(w, z, 14, "Revenus", eurosSignes(gagne), 16, teinte(2));
        ligneResume(w, z, 42, "Dépenses", eurosSignes(-depense), 16, encre());
        w.line(z.x + 18, z.y + 74, z.droite() - 18, z.y + 74, 1, trait());
        ligneResume(w, z, 84, "Reste du mois", eurosSignes(gagne - depense), 20, if (gagne < depense) alerte() else teinte(2));
        ligneResume(w, z, 120, "Solde à la fin du mois", euros(b.solde(app.mois)), 14, encrePale());
    }

    // Un clic sur une catégorie ne montre que ses opérations ; un autre les montre toutes.
    private method dessineParts(app: App, z: Zone) {
        let page = app.page;
        let w = page.w;
        page.carte(z);
        let parts = app.budget.parts(app.budget.duMois(app.mois, ""));
        w.text(z.x + 18, z.y + 14, "Où part l'argent", 16, encre());
        if (parts.length == 0) { w.text(z.x + 18, z.y + 46, "Aucune dépense ce mois-ci.", 15, encrePale()); return; }
        let plus = max(1, parts[0].centimes);
        categories.choisi = parts.map(p => p.categorie.nom).indexOf(cherche) ?? -1;
        let avant = categories.choisi;
        categories.dessine(page, zone(z.x + 6, z.y + 42, z.largeur - 12, z.hauteur - 50), parts.length, 50, (c, i, place) => {
            let p = parts[i];
            let limite = p.categorie.limite;
            let estDepassee = limite != null && p.centimes > limite;
            let montant = eurosRonds(p.centimes) + (if (limite != null) " / ${eurosRonds(limite)}" else "");
            c.ecrisADroite(place.droite() - 12, place.y + 8, montant, 15, if (estDepassee) alerte() else encre());
            let libre = place.droite() - 24 - c.textWidth(montant, 15);
            c.text(12, place.y + 8, c.coupe(p.categorie.nom, 15, libre - 12), 15, encre());
            let part = double(p.centimes) / (if (limite != null) max(1, limite) else plus);
            c.barre(zone(12, place.y + 32, place.largeur - 24, 8), part, if (estDepassee) alerte() else teinte(p.categorie.couleur));
        });
        let voulue = categories.choisi;
        if (page.clique(zone(z.x + 6, z.y + 42, z.largeur - 12, z.hauteur - 50)) && voulue >= 0) {
            cherche = if (voulue == avant) "" else parts[voulue].categorie.nom;
        }
    }
}

private method ligneResume(w: Window, z: Zone, y: double, nom: string, valeur: string, taille: double, couleur: Color) {
    w.text(z.x + 18, z.y + y + (w.textHeight(taille) - w.textHeight(15)) / 2, nom, 15, encrePale());
    w.ecrisADroite(z.droite() - 18, z.y + y, valeur, taille, couleur);
}

// --- Une année ---

class EcranAnnee {
    method dessine(app: App) {
        let page = app.page;
        let w = page.w;
        let b = app.budget;
        let annee = app.mois.year;
        let duAn = b.operations.filter(o => o.jour.year == annee);
        let gains = [0; 12];
        let pertes = [0; 12];
        for (let o in duAn) {
            if (o.centimes > 0) { gains[o.jour.month - 1] += o.centimes; } else { pertes[o.jour.month - 1] -= o.centimes; }
        }

        let z = zone(MARGE, HAUT, w.width - 2 * MARGE, 316);
        page.carte(z);
        let series = [
            Serie { nom: "Revenus", couleur: teinte(2), valeurs: gains.map(c => c / 100.0) },
            Serie { nom: "Dépenses", couleur: teinte(4), valeurs: pertes.map(c => c / 100.0) }
        ];
        var x = z.x + 20;
        for (let s in series) {
            w.circle(x + 6, z.y + 23, 6, s.couleur);
            w.text(x + 18, z.y + 14, s.nom, 15, encre());
            x += w.textWidth(s.nom, 15) + 46;
        }
        let survole = page.histogramme(zone(z.x + 12, z.y + 44, z.largeur - 32, z.hauteur - 52), MOIS_COURTS.copy(), series, v => eurosRonds(round(v * 100)));
        if (survole >= 0) {
            let texte = "${MOIS[survole]} : ${eurosSignes(gains[survole])}, ${eurosSignes(-pertes[survole])}, reste ${eurosSignes(gains[survole] - pertes[survole])}";
            w.ecrisADroite(z.droite() - 20, z.y + 14, texte, 15, encre());
            if (page.clique(z)) { app.mois = date(annee, survole + 1, 1); app.ecran = 0; }
        }

        let resume = zone(MARGE, z.bas() + 16, 312, w.height - z.bas() - 40);
        page.carte(resume);
        let gagne = gains.sum();
        let depense = pertes.sum();
        let pleins = max(1, [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11].filter(m => gains[m] + pertes[m] > 0).length);
        ligneResume(w, resume, 18, "Revenus", eurosSignes(gagne), 16, teinte(2));
        ligneResume(w, resume, 48, "Dépenses", eurosSignes(-depense), 16, encre());
        ligneResume(w, resume, 78, "Reste", eurosSignes(gagne - depense), 20, if (gagne < depense) alerte() else teinte(2));
        w.line(resume.x + 18, resume.y + 116, resume.droite() - 18, resume.y + 116, 1, trait());
        ligneResume(w, resume, 128, "Dépenses par mois", euros(depense / pleins), 16, encre());
        ligneResume(w, resume, 158, "Reste par mois", eurosSignes((gagne - depense) / pleins), 16, encre());

        dessineAnneau(app, zone(352, z.bas() + 16, w.width - 352 - MARGE, w.height - z.bas() - 40), b.parts(duAn).filter(p => p.centimes > 0), depense, pleins);
    }

    private method dessineAnneau(app: App, z: Zone, parts: Part[], total: int, mois: int) {
        let w = app.page.w;
        app.page.carte(z);
        let rayon = min(96, z.hauteur / 2 - 20);
        let centre = z.x + 28 + rayon;
        w.anneau(centre, z.y + z.hauteur / 2, rayon, 30, parts.map(p => double(p.centimes)), parts.map(p => teinte(p.categorie.couleur)));
        w.ecrisAuCentre(zone(centre - rayon, z.y, 2 * rayon, z.hauteur), eurosRonds(total), 18, encre());
        let hauteur = 27;
        let place = floor((z.hauteur - 28) / hauteur);
        for (let i, p in parts) {
            if (i >= place) { break; }
            let y = z.y + 16 + i * hauteur;
            let x = centre + rayon + 30;
            w.circle(x, y + 10, 6, teinte(p.categorie.couleur));
            w.text(x + 14, y, w.coupe(p.categorie.nom, 15, 130), 15, encre());
            w.ecrisADroite(z.droite() - 112, y, "${round(100.0 * p.centimes / max(1, total))} %", 15, encrePale());
            w.ecrisADroite(z.droite() - 18, y, "${eurosRonds(p.centimes / mois)}/mois", 15, encre());
        }
    }
}

// --- Les catégories ---

class EcranCategories {
    let liste: Liste = Liste { };
    private var ouverte: Categorie? = null;     // celle dont on modifie les champs
    private var nom: string = "";
    private var limite: string = "";
    private var erreur: string = "";

    method ouvre(c: Categorie?) {
        ouverte = c;
        nom = c?.nom ?? "";
        limite = if (let montant = c?.limite) nombre(montant) else "";
        erreur = "";
    }

    method dessine(app: App) {
        let page = app.page;
        let w = page.w;
        let b = app.budget;
        let z = zone(MARGE, HAUT, 560, w.height - HAUT - 24);
        page.carte(z);
        let usages: int[string] = [];
        for (let o in b.operations) { usages[o.categorie] = (usages[o.categorie] ?? 0) + 1; }
        liste.dessine(page, z.reduite(6), b.categories.length, 46, (c, i, place) => {
            let k = b.categories[i];
            c.circle(24, place.y + place.hauteur / 2, 7, teinte(k.couleur));
            c.ecrisDans(zone(place.x, place.y, 270, place.hauteur), 44, k.nom, 17, encre());
            let n = usages[k.nom] ?? 0;
            c.ecrisDans(place, 284, if (n > 1) "${n} opérations" else if (n == 1) "1 opération" else "inutilisée", 14, encrePale());
            let droite = if (k.estRevenu) "revenu" else if (let limite = k.limite) "${eurosRonds(limite)} par mois" else "";
            c.ecrisADroite(place.droite() - 14, place.y + (place.hauteur - c.textHeight(15)) / 2, droite, 15, if (k.limite != null) encre() else encrePale());
        });
        let choisie = if (liste.choisi >= 0) b.categories[liste.choisi] else null;
        if (choisie != ouverte) { ouvre(choisie); }

        let d = zone(600, HAUT, w.width - 600 - MARGE, w.height - HAUT - 24);
        page.carte(d);
        let x = d.x + 22;
        let large = d.largeur - 44;
        if (page.bouton(zone(x, d.bas() - 104, large, 38), "Ajouter une dépense", Style.Simple)) { ajoute(app, false); }
        if (page.bouton(zone(x, d.bas() - 58, large, 38), "Ajouter un revenu", Style.Simple)) { ajoute(app, true); }
        if (choisie == null) { w.text(x, d.y + 22, "Choisissez une catégorie\npour la modifier.", 16, encrePale()); return; }

        w.text(x, d.y + 20, "Nom", 14, encrePale());
        nom = page.champ(x, d.y + 40, large, nom, "Un nom");
        var y = d.y + 92;
        if (!choisie.estRevenu) {
            w.text(x, y, "À ne pas dépasser par mois", 14, encrePale());
            limite = page.champ(x, y + 20, 160, limite, "sans limite");
            w.text(x + 170, y + 26, "€", 20, encrePale());
            y += 72;
        }
        w.text(x, y, "Couleur", 14, encrePale());
        for (let i in 0..9) {
            let place = zone(x + (i % 5) * 44, y + 22 + (i / 5) * 40, 36, 34);
            if (i == choisie.couleur % 10) { w.roundRect(place.x, place.y, place.largeur, place.hauteur, 8, encre()); }
            w.roundRect(place.x + 3, place.y + 3, 30, 28, 6, teinte(i));
            if (page.clique(place) && i != choisie.couleur) { app.change("Couleur changée", () => { choisie.couleur = i; }); }
        }
        y += 116;
        if (erreur != "") { w.text(x, y, erreur, 14, alerte()); }
        y += 26;
        let veut = page.bouton(zone(x, y, 130, 38), "Enregistrer", Style.Plein) || w.isTyping() && page.estActive && w.wasPressed(Key.Enter);
        if (veut) { enregistre(app, choisie); }
        else if ((usages[choisie.nom] ?? 0) == 0 && page.bouton(zone(x + 142, y, 110, 38), "Supprimer", Style.Danger)) {
            app.change("« ${choisie.nom} » supprimée", () => { b.categories.removeAt(liste.choisi); });
            liste.choisi = -1;
        }
    }

    private method ajoute(app: App, estRevenu: bool) {
        let b = app.budget;
        var nom = if (estRevenu) "Nouveau revenu" else "Nouvelle dépense";
        for (var n = 2; b.categorie(nom) != null; n++) { nom = "${nom.split(" (")[0]} (${n})"; }
        app.change("« ${nom} » ajoutée", () => { b.categories.push(Categorie { nom: nom, couleur: b.categories.length % 10, estRevenu: estRevenu }); });
        liste.choisis(b.categories.length - 1, 46, app.page.w.height - HAUT - 36);
    }

    private method enregistre(app: App, c: Categorie) {
        let b = app.budget;
        let neuf = nom.trim();
        let montant = if (limite.trim() == "") null else lisMontant(limite);
        if (neuf == "") { erreur = "Il faut un nom."; return; }
        if (neuf != c.nom && b.categorie(neuf) != null) { erreur = "Ce nom est déjà pris."; return; }
        if (limite.trim() != "" && (montant ?? 0) <= 0) { erreur = "Cette limite n'est pas un montant."; return; }
        app.change("« ${neuf} » enregistrée", () => { b.renomme(c, neuf); c.limite = montant; });
        ouvre(c);
    }
}
