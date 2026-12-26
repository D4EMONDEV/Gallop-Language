// Les trois écrans : un mois, une année, et les catégories.
import app;
import dates;
import elements;
import elements.charts;
import formulaire;
import french;
import modele;

private let HAUT = 80.0;        // sous la barre du haut
private let MARGE = 24.0;

// --- Un mois ---

class EcranMois {
    let operations: ScrollList = ScrollList { };
    let categories: ScrollList = ScrollList { usesKeys: false };
    var cherche: string = "";
    private var choisie: Operation? = null;
    private var estAMontrer: bool = false;      // elle vient d'être écrite : la liste défile jusqu'à elle
    private var vu: string = "";                // le mois et la recherche de la dernière image

    // Choisit cette opération et la montre.
    method montre(o: Operation) { choisie = o; estAMontrer = true; cherche = ""; }

    method dessine(app: App) {
        let page = app.page;
        let w = page.window;
        let b = app.budget;
        cherche = page.field(MARGE, HAUT, 616, cherche, "Chercher un libellé ou une catégorie");
        if (cherche != "" && page.button(area(MARGE + 576, HAUT + 3, 34, 30), "×", Style.Plain)) { cherche = ""; }
        let trouvees = b.duMois(app.mois, cherche);
        let vue = "${app.mois} ${cherche}";
        if (vue != vu) { operations.reset(); vu = vue; }

        let z = area(MARGE, HAUT + 48, 616, w.height - HAUT - 72);
        page.card(z);
        let rang = if (let voulue = choisie) trouvees.indexOf(voulue) ?? -1 else -1;
        if (estAMontrer && rang >= 0) { operations.select(rang, 44, z.height - 12); } else { operations.selected = rang; }
        estAMontrer = false;
        let estOuverte = operations.draw(page, z.shrunk(6), trouvees.length, 44, (c, i, place) => {
            let o = trouvees[i];
            let categorie = b.categorie(o.categorie);
            c.textIn(place, 14, o.jour.dayAndMonth(), 15, paleInk());
            c.textIn(area(place.x, place.y, 312, place.height), 74, o.libelle, 17, ink());
            if (o.chaqueMois != null) { c.textIn(area(place.x, place.y, 340, place.height), 318, "↻", 16, paleInk()); }
            c.circle(352, place.y + place.height / 2, 5, chartColor(categorie?.couleur ?? 9));
            c.textIn(area(place.x, place.y, 480, place.height), 364, o.categorie, 15, paleInk());
            c.textRight(place.right() - 12, place.y + (place.height - c.textHeight(17)) / 2, signedEuros(o.centimes), 17, if (o.centimes > 0) chartColor(2) else ink());
        });
        if (trouvees.length == 0) {
            w.textCenter(area(z.x, z.y, z.width, z.height - 30), if (cherche != "") "Rien ne correspond à « ${w.fitText(cherche, 18, 300)} »." else "Aucune opération en ${app.mois.nomDuMois().toLower()}.", 18, paleInk());
            w.textCenter(area(z.x, z.y + 30, z.width, z.height - 30), "Ctrl+N pour en ajouter une", 15, paleInk());
        }
        let o = if (operations.selected >= 0) trouvees[operations.selected] else null;
        choisie = o;
        if (o != null) {
            w.text(MARGE + 8, w.height - 20, "Entrée ou double clic pour modifier, Suppr pour supprimer", 13, paleInk());
            if (estOuverte) { app.formulaire = modification(o, app.calendrier()); }
            else if (page.wasTyped(Key.Delete)) { app.supprime(o); }
        }

        dessineResume(app, area(664, HAUT, 312, 158));
        dessineParts(app, area(664, HAUT + 172, 312, w.height - HAUT - 196));
    }

    private method dessineResume(app: App, z: Area) {
        let w = app.page.window;
        let b = app.budget;
        let toutes = b.duMois(app.mois, "");
        let gagne = b.revenus(toutes);
        let depense = b.depenses(toutes);
        app.page.card(z);
        ligneResume(w, z, 14, "Revenus", signedEuros(gagne), 16, chartColor(2));
        ligneResume(w, z, 42, "Dépenses", signedEuros(-depense), 16, ink());
        w.line(z.x + 18, z.y + 74, z.right() - 18, z.y + 74, 1, outline());
        ligneResume(w, z, 84, "Reste du mois", signedEuros(gagne - depense), 20, if (gagne < depense) danger() else chartColor(2));
        ligneResume(w, z, 120, "Solde à la fin du mois", euros(b.solde(app.mois)), 14, paleInk());
    }

    // Un clic sur une catégorie ne montre que ses opérations ; un autre les montre toutes.
    private method dessineParts(app: App, z: Area) {
        let page = app.page;
        let w = page.window;
        page.card(z);
        let parts = app.budget.parts(app.budget.duMois(app.mois, ""));
        w.text(z.x + 18, z.y + 14, "Où part l'argent", 16, ink());
        if (parts.length == 0) { w.text(z.x + 18, z.y + 46, "Aucune dépense ce mois-ci.", 15, paleInk()); return; }
        let plus = max(1, parts[0].centimes);
        categories.selected = parts.map(p => p.categorie.nom).indexOf(cherche) ?? -1;
        let avant = categories.selected;
        categories.draw(page, area(z.x + 6, z.y + 42, z.width - 12, z.height - 50), parts.length, 50, (c, i, place) => {
            let p = parts[i];
            let limite = p.categorie.limite;
            let estDepassee = limite != null && p.centimes > limite;
            let montant = roundEuros(p.centimes) + (if (limite != null) " / ${roundEuros(limite)}" else "");
            c.textRight(place.right() - 12, place.y + 8, montant, 15, if (estDepassee) danger() else ink());
            let libre = place.right() - 24 - c.textWidth(montant, 15);
            c.text(12, place.y + 8, c.fitText(p.categorie.nom, 15, libre - 12), 15, ink());
            let part = double(p.centimes) / (if (limite != null) max(1, limite) else plus);
            c.bar(area(12, place.y + 32, place.width - 24, 8), part, if (estDepassee) danger() else chartColor(p.categorie.couleur));
        });
        let voulue = categories.selected;
        if (page.wasClicked(area(z.x + 6, z.y + 42, z.width - 12, z.height - 50)) && voulue >= 0) {
            cherche = if (voulue == avant) "" else parts[voulue].categorie.nom;
        }
    }
}

private method ligneResume(w: Window, z: Area, y: double, nom: string, valeur: string, taille: double, couleur: Color) {
    w.text(z.x + 18, z.y + y + (w.textHeight(taille) - w.textHeight(15)) / 2, nom, 15, paleInk());
    w.textRight(z.right() - 18, z.y + y, valeur, taille, couleur);
}

// --- Une année ---

class EcranAnnee {
    method dessine(app: App) {
        let page = app.page;
        let w = page.window;
        let b = app.budget;
        let annee = app.mois.year;
        let duAn = b.operations.filter(o => o.jour.year == annee);
        let rangs = [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11];
        let gains = [0; 12];
        let pertes = [0; 12];
        for (let o in duAn) {
            if (o.centimes > 0) { gains[o.jour.month - 1] += o.centimes; } else { pertes[o.jour.month - 1] -= o.centimes; }
        }

        let z = area(MARGE, HAUT, w.width - 2 * MARGE, 316);
        page.card(z);
        let series = [
            Series { name: "Revenus", color: chartColor(2), values: gains.map(c => c / 100.0) },
            Series { name: "Dépenses", color: chartColor(4), values: pertes.map(c => c / 100.0) }
        ];
        var x = z.x + 20;
        for (let s in series) {
            w.circle(x + 6, z.y + 23, 6, s.color);
            w.text(x + 18, z.y + 14, s.name, 15, ink());
            x += w.textWidth(s.name, 15) + 46;
        }
        let survole = page.histogram(area(z.x + 12, z.y + 44, z.width - 32, z.height - 52), rangs.map(m => capitalized(shortMonthName(m + 1))), series, v => roundEuros(round(v * 100)));
        if (survole >= 0) {
            let texte = "${capitalized(monthName(survole + 1))} : ${signedEuros(gains[survole])}, ${signedEuros(-pertes[survole])}, reste ${signedEuros(gains[survole] - pertes[survole])}";
            w.textRight(z.right() - 20, z.y + 14, texte, 15, ink());
            if (page.wasClicked(z)) { app.mois = date(annee, survole + 1, 1); app.ecran = 0; }
        }

        let resume = area(MARGE, z.bottom() + 16, 312, w.height - z.bottom() - 40);
        page.card(resume);
        let gagne = gains.sum();
        let depense = pertes.sum();
        let pleins = max(1, rangs.filter(m => gains[m] + pertes[m] > 0).length);
        ligneResume(w, resume, 18, "Revenus", signedEuros(gagne), 16, chartColor(2));
        ligneResume(w, resume, 48, "Dépenses", signedEuros(-depense), 16, ink());
        ligneResume(w, resume, 78, "Reste", signedEuros(gagne - depense), 20, if (gagne < depense) danger() else chartColor(2));
        w.line(resume.x + 18, resume.y + 116, resume.right() - 18, resume.y + 116, 1, outline());
        ligneResume(w, resume, 128, "Dépenses par mois", euros(depense / pleins), 16, ink());
        ligneResume(w, resume, 158, "Reste par mois", signedEuros((gagne - depense) / pleins), 16, ink());

        dessineAnneau(app, area(352, z.bottom() + 16, w.width - 352 - MARGE, w.height - z.bottom() - 40), b.parts(duAn).filter(p => p.centimes > 0), depense, pleins);
    }

    private method dessineAnneau(app: App, z: Area, parts: Part[], total: int, mois: int) {
        let w = app.page.window;
        app.page.card(z);
        let rayon = min(96, z.height / 2 - 20);
        let centre = z.x + 28 + rayon;
        w.ring(centre, z.y + z.height / 2, rayon, 30, parts.map(p => double(p.centimes)), parts.map(p => chartColor(p.categorie.couleur)));
        w.textCenter(area(centre - rayon, z.y, 2 * rayon, z.height), roundEuros(total), 18, ink());
        let hauteur = 27;
        let place = floor((z.height - 28) / hauteur);
        for (let i, p in parts) {
            if (i >= place) { break; }
            let y = z.y + 16 + i * hauteur;
            let x = centre + rayon + 30;
            w.circle(x, y + 10, 6, chartColor(p.categorie.couleur));
            w.text(x + 14, y, w.fitText(p.categorie.nom, 15, 130), 15, ink());
            w.textRight(z.right() - 112, y, "${round(100.0 * p.centimes / max(1, total))} %", 15, paleInk());
            w.textRight(z.right() - 18, y, "${roundEuros(p.centimes / mois)}/mois", 15, ink());
        }
    }
}

// --- Les catégories ---

class EcranCategories {
    let liste: ScrollList = ScrollList { };
    private var ouverte: Categorie? = null;     // celle dont on modifie les champs
    private var nom: string = "";
    private var limite: string = "";
    private var erreur: string = "";

    method ouvre(c: Categorie?) {
        ouverte = c;
        nom = c?.nom ?? "";
        limite = if (let montant = c?.limite) amount(montant) else "";
        erreur = "";
    }

    method dessine(app: App) {
        let page = app.page;
        let w = page.window;
        let b = app.budget;
        let z = area(MARGE, HAUT, 560, w.height - HAUT - 24);
        page.card(z);
        let usages: int[string] = [];
        for (let o in b.operations) { usages[o.categorie] = (usages[o.categorie] ?? 0) + 1; }
        liste.draw(page, z.shrunk(6), b.categories.length, 46, (c, i, place) => {
            let k = b.categories[i];
            c.circle(24, place.y + place.height / 2, 7, chartColor(k.couleur));
            c.textIn(area(place.x, place.y, 270, place.height), 44, k.nom, 17, ink());
            let n = usages[k.nom] ?? 0;
            c.textIn(place, 284, if (n > 1) "${n} opérations" else if (n == 1) "1 opération" else "inutilisée", 14, paleInk());
            let droite = if (k.estRevenu) "revenu" else if (let limite = k.limite) "${roundEuros(limite)} par mois" else "";
            c.textRight(place.right() - 14, place.y + (place.height - c.textHeight(15)) / 2, droite, 15, if (k.limite != null) ink() else paleInk());
        });
        let choisie = if (liste.selected >= 0) b.categories[liste.selected] else null;
        if (choisie != ouverte) { ouvre(choisie); }

        let d = area(600, HAUT, w.width - 600 - MARGE, w.height - HAUT - 24);
        page.card(d);
        let x = d.x + 22;
        let large = d.width - 44;
        if (page.button(area(x, d.bottom() - 104, large, 38), "Ajouter une dépense", Style.Plain)) { ajoute(app, false); }
        if (page.button(area(x, d.bottom() - 58, large, 38), "Ajouter un revenu", Style.Plain)) { ajoute(app, true); }
        if (choisie == null) { w.text(x, d.y + 22, "Choisissez une catégorie\npour la modifier.", 16, paleInk()); return; }

        w.text(x, d.y + 20, "Nom", 14, paleInk());
        nom = page.field(x, d.y + 40, large, nom, "Un nom");
        var y = d.y + 92;
        if (!choisie.estRevenu) {
            w.text(x, y, "À ne pas dépasser par mois", 14, paleInk());
            limite = page.field(x, y + 20, 160, limite, "sans limite");
            w.text(x + 170, y + 26, "€", 20, paleInk());
            y += 72;
        }
        w.text(x, y, "Couleur", 14, paleInk());
        for (let i in 0..9) {
            let place = area(x + (i % 5) * 44, y + 22 + (i / 5) * 40, 36, 34);
            if (i == choisie.couleur % 10) { w.roundRect(place.x, place.y, place.width, place.height, 8, ink()); }
            w.roundRect(place.x + 3, place.y + 3, 30, 28, 6, chartColor(i));
            if (page.wasClicked(place) && i != choisie.couleur) { app.change("Couleur changée", () => { choisie.couleur = i; }); }
        }
        y += 116;
        if (erreur != "") { w.text(x, y, erreur, 14, danger()); }
        y += 26;
        let veut = page.button(area(x, y, 130, 38), "Enregistrer", Style.Strong) || w.isTyping() && page.isActive && w.wasPressed(Key.Enter);
        if (veut) { enregistre(app, choisie); }
        else if ((usages[choisie.nom] ?? 0) == 0 && page.button(area(x + 142, y, 110, 38), "Supprimer", Style.Danger)) {
            app.change("« ${choisie.nom} » supprimée", () => { b.categories.removeAt(liste.selected); });
            liste.selected = -1;
        }
    }

    private method ajoute(app: App, estRevenu: bool) {
        let b = app.budget;
        var nom = if (estRevenu) "Nouveau revenu" else "Nouvelle dépense";
        for (var n = 2; b.categorie(nom) != null; n++) { nom = "${nom.split(" (")[0]} (${n})"; }
        app.change("« ${nom} » ajoutée", () => { b.categories.push(Categorie { nom: nom, couleur: b.categories.length % 10, estRevenu: estRevenu }); });
        liste.select(b.categories.length - 1, 46, app.page.window.height - HAUT - 36);
    }

    private method enregistre(app: App, c: Categorie) {
        let b = app.budget;
        let neuf = nom.trim();
        let montant = if (limite.trim() == "") null else parseEuros(limite);
        if (neuf == "") { erreur = "Il faut un nom."; return; }
        if (neuf != c.nom && b.categorie(neuf) != null) { erreur = "Ce nom est déjà pris."; return; }
        if (limite.trim() != "" && (montant ?? 0) <= 0) { erreur = "Cette limite n'est pas un montant."; return; }
        app.change("« ${neuf} » enregistrée", () => { b.renomme(c, neuf); c.limite = montant; });
        ouvre(c);
    }
}
