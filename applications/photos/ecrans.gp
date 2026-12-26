// Les écrans : les photos d'un mois, une photo en grand, et les doublons.
import app;
import boites;
import doublons;
import elements;
import photo;

let HAUT = 64.0;                        // la barre du haut
private let MARGE = 20.0;
private let COTE = 212.0;               // la liste des mois

// Dessine cette image au milieu de cette place, sans la déformer ni l'agrandir plus que `zoom` fois. Donne la place qu'elle occupe.
private method(Zone) pose(c: Canvas, image: Image, z: Zone, zoom: double) {
    let echelle = min(zoom, min(z.largeur / image.width, z.hauteur / image.height));
    let l = image.width * echelle;
    let h = image.height * echelle;
    let ici = zone(z.x + (z.largeur - l) / 2, z.y + (z.hauteur - h) / 2, l, h);
    c.image(image, ici.x, ici.y, l, h);
    return ici;
}

private method vignette(app: App, c: Canvas, p: Photo, z: Zone) {
    if (let image = app.vignettes.de(p.chemin)) { pose(c, image, z, 1); return; }
    c.roundRect(z.x, z.y, z.largeur, z.hauteur, 6, papier());
    if (app.vignettes.estIllisible(p.chemin)) { c.ecrisAuCentre(z, extension(p.nom()).toUpper(), 18, encrePale()); }
}

// --- Les photos ---

class EcranPhotos {
    private let mois: Liste = Liste { estAuClavier: false };
    private let grille: Liste = Liste { };
    private var choisie: string = "";           // la rubrique montrée : son titre et l'année
    private var grande: bool = false;

    method oublie() { choisie = ""; grande = false; grille.remonte(); mois.remonte(); }
    method(bool) estGrande() { return grande; }

    // Ce qui désigne une rubrique, même quand d'autres viennent s'ajouter avant elle.
    private method(string) cleDe(r: Rubrique) { return "${r.titre} ${if (r.estMois) "${r.photos[0].date!.year}" else ""}"; }

    // Celle que l'on montre ; la première tant que l'on n'a rien choisi.
    method(Rubrique?) rubrique(app: App) {
        if (app.rubriques.length == 0) { return null; }
        let rang = max(0, app.rubriques.map(r => cleDe(r)).indexOf(choisie) ?? 0);
        mois.choisi = rang;
        return app.rubriques[rang];
    }

    method(Photo?) photo(app: App) {
        let photos = rubrique(app)?.photos ?? [];
        return if (grille.choisi >= 0 && grille.choisi < photos.length) photos[grille.choisi] else null;
    }

    method dessine(app: App) {
        let page = app.page;
        let w = page.w;
        let bas = if (app.estEnLecture() || app.travail != null) 44 else 0;
        let r = rubrique(app);
        let gauche = zone(MARGE, HAUT + 16, COTE, w.height - HAUT - 32 - bas);
        let droite = zone(MARGE * 2 + COTE, HAUT + 16, w.width - COTE - MARGE * 3, gauche.hauteur);
        page.carte(gauche);
        page.carte(droite);
        if (r == null) {
            w.ecrisAuCentre(droite, if (app.estEnLecture()) "Lecture du dossier..." else "Il n'y a pas de photo dans ce dossier.", 18, encrePale());
            return;
        }

        let avant = mois.choisi;
        mois.dessine(page, gauche.reduite(6), app.rubriques.length, 34, (c, i, place) => {
            let une = app.rubriques[i];
            c.ecrisDans(place, if (une.estMois) 30 else 12, une.titre, if (une.estMois) 16 else 18, encre());
            c.ecrisADroite(place.droite() - 10, place.y + (place.hauteur - c.textHeight(14)) / 2, enNombre(une.photos.length), 14, encrePale());
        });
        if (mois.choisi != avant && mois.choisi >= 0) { choisie = cleDe(app.rubriques[mois.choisi]); grille.remonte(); return; }

        let titre = if (r.estMois) "${r.titre} ${r.photos[0].date!.year}" else r.titre;
        w.text(droite.x + 18, droite.y + 14, titre, 20, encre());
        w.ecrisADroite(droite.droite() - 18, droite.y + 17, compte(r.photos.length, "photo"), 15, encrePale());
        let z = zone(droite.x + 8, droite.y + 50, droite.largeur - 16, droite.hauteur - 86);
        grille.colonnes = max(1, floor(z.largeur / 162));
        let estOuverte = grille.dessine(page, z, r.photos.length, 128, (c, i, place) => { vignette(app, c, r.photos[i], place.reduite(6)); });
        if (let p = photo(app)) { w.ecrisDans(zone(z.x, z.bas() + 4, z.largeur - 10, 28), z.x + 10, decris(p), 14, encrePale()); }
        else { w.ecrisDans(zone(z.x, z.bas() + 4, z.largeur - 10, 28), z.x + 10, "Double clic ou Entrée pour voir une photo en grand", 14, encrePale()); }
        if (estOuverte) { grande = true; }
    }

    private method(string) decris(p: Photo) {
        return "${p.nom()}   ·   ${if (let d = p.date) enJour(d) else "sans date"}   ·   ${enOctets(p.taille)}   ·   ${enCourt(dossierDe(p.chemin))}";
    }

    // Une photo, sur toute la fenêtre.
    method dessineGrande(app: App) {
        let page = app.page;
        let w = page.w;
        let photos = rubrique(app)?.photos ?? [];
        if (grille.choisi < 0 || grille.choisi >= photos.length) { grande = false; return; }
        let i = grille.choisi;
        w.clear(rgb(18, 20, 26));
        let tout = zone(0, 0, w.width, w.height - 44);
        if (let image = app.grandes.de(photos[i].chemin)) { pose(w, image, tout, 1); }
        else if (app.grandes.estIllisible(photos[i].chemin)) { w.ecrisAuCentre(tout, "Cette photo ne s'affiche pas ici.", 18, rgb(170, 176, 190)); }
        else if (let petite = app.vignettes.de(photos[i].chemin)) { pose(w, petite, tout, 8); }
        for (let voisine in [i + 1, i - 1]) { if (voisine >= 0 && voisine < photos.length) { app.grandes.de(photos[voisine].chemin); } }

        w.ecrisDans(zone(0, w.height - 44, w.width - 260, 44), 20, decris(photos[i]), 14, rgb(200, 205, 216));
        w.ecrisADroite(w.width - 20, w.height - 31, "${enNombre(i + 1)} sur ${enNombre(photos.length)}   ·   Échap pour revenir", 14, rgb(140, 146, 160));
        var voulu = i;
        if (page.touche(Key.Right) || page.touche(Key.Space) || page.clique(zone(w.width * 0.66, 0, w.width * 0.34, tout.hauteur))) { voulu++; }
        if (page.touche(Key.Left) || page.clique(zone(0, 0, w.width * 0.33, tout.hauteur))) { voulu--; }
        if (page.touche(Key.Home)) { voulu = 0; }
        if (page.touche(Key.End)) { voulu = photos.length - 1; }
        let z = zone(0, 0, w.width, w.height - HAUT - 32 - 86);
        if (voulu != i) { grille.choisis(max(0, min(voulu, photos.length - 1)), 128, z.hauteur); }
        if (w.wasPressed(Key.Escape) || w.wasPressed(Key.Enter)) { grande = false; }
    }
}

// --- Les doublons ---

class EcranDoublons {
    private let liste: Liste = Liste { };

    method dessine(app: App) {
        let page = app.page;
        let w = page.w;
        let bas = if (app.estEnLecture() || app.travail != null) 44 else 0;
        let enTrop = app.groupes.map(g => g.enTrop()).flatten();
        let z = zone(MARGE, HAUT + 72, w.width - 2 * MARGE, w.height - HAUT - 88 - bas);
        page.carte(z);
        if (app.groupes.length == 0) {
            w.ecrisAuCentre(z, if (app.chercheEncore()) "Recherche des doublons..." else "Aucune photo n'est en double.", 18, encrePale());
            return;
        }
        let texte = if (enTrop.length == 0) "Vous gardez tout." else "${compte(enTrop.length, "photo")} en trop, ${enOctets(enTrop.map(p => p.taille).sum())} : cliquez sur celle à garder.";
        w.ecrisDans(zone(MARGE, HAUT + 18, 660, 38), MARGE + 4, texte, 17, encre());
        let peut = enTrop.length > 0 && app.travail == null;
        if (page.bouton(zone(w.width - MARGE - 330, HAUT + 18, 330, 38), "Mettre ${if (enTrop.length > 1) "les ${enNombre(enTrop.length)} autres" else "l'autre"} à la corbeille", if (peut) Style.Danger else Style.Simple) && peut) {
            app.boite = BoiteCorbeille(app.groupes);
        }
        let dedans = z.reduite(6);
        liste.dessine(page, dedans, app.groupes.length, 184, (c, i, place) => { groupe(app, c, app.groupes[i], place, dedans); });
    }

    // Les copies d'une photo, côte à côte. `dedans` : où est la liste dans la fenêtre, pour savoir où l'on clique.
    private method groupe(app: App, c: Canvas, g: Groupe, place: Zone, dedans: Zone) {
        let page = app.page;
        let estDans = (z: Zone) => page.clique(zone(dedans.x + z.x, dedans.y + z.y, z.largeur, z.hauteur)) && page.w.mouseY >= dedans.y && page.w.mouseY < dedans.bas();
        c.line(place.x + 10, place.bas(), place.droite() - 10, place.bas(), 1, trait());
        let jour = if (let d = g.photos[g.gardee].date) enJour(d) else "sans date";
        c.ecrisDans(zone(place.x, place.y + 8, 600, 22), place.x + 14, "${g.photos.length} fois la même   ·   ${enOctets(g.photos[0].taille)}   ·   ${jour}", 14, encrePale());

        let tout = zone(place.droite() - 130, place.y + 6, 118, 26);
        c.roundRect(tout.x, tout.y, tout.largeur, tout.hauteur, 13, if (g.estIgnore) accent() else trait());
        if (!g.estIgnore) { c.roundRect(tout.x + 1, tout.y + 1, tout.largeur - 2, tout.hauteur - 2, 12, Color.White); }
        c.ecrisAuCentre(tout, "Tout garder", 14, if (g.estIgnore) Color.White else encre());
        if (estDans(tout)) { g.estIgnore = !g.estIgnore; }

        let montrees = min(g.photos.length, 5);
        let largeur = (place.largeur - 20) / 5;
        for (let i in 0..<montrees) {
            let z = zone(place.x + 10 + i * largeur, place.y + 38, largeur - 8, 140);
            let estGardee = i == g.gardee || g.estIgnore;
            if (estGardee) { c.roundRect(z.x, z.y, z.largeur, z.hauteur, 8, accentPale()); }
            vignette(app, c, g.photos[i], zone(z.x + 6, z.y + 6, z.largeur - 12, 88));
            let reste = g.photos.length - montrees;
            c.ecrisDans(zone(z.x, z.y + 96, z.largeur - 6, 20), z.x + 6, g.photos[i].nom(), 14, encre());
            let detail = if (i == montrees - 1 && reste > 0) "et ${compte(reste, "autre")}" else enCourt(dossierDe(g.photos[i].chemin));
            c.ecrisDans(zone(z.x, z.y + 115, z.largeur - 6, 20), z.x + 6, detail, 12, if (estGardee) accent() else encrePale());
            if (estDans(z)) { g.gardee = i; g.estIgnore = false; }
        }
    }
}
