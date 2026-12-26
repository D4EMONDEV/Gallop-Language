// Les écrans : les photos d'un mois, une photo en grand, et les doublons.
import app;
import boites;
import doublons;
import elements;
import french;
import paths;
import photo;

let HAUT = 64.0;                        // la barre du haut
private let MARGE = 20.0;
private let COTE = 212.0;               // la liste des mois

// Dessine cette image au milieu de cette place, sans la déformer ni l'agrandir plus que `zoom` fois. Donne la place qu'elle occupe.
private method(Area) pose(c: Canvas, image: Image, z: Area, zoom: double) {
    let echelle = min(zoom, min(z.width / image.width, z.height / image.height));
    let l = image.width * echelle;
    let h = image.height * echelle;
    let ici = area(z.x + (z.width - l) / 2, z.y + (z.height - h) / 2, l, h);
    c.image(image, ici.x, ici.y, l, h);
    return ici;
}

private method vignette(app: App, c: Canvas, p: Photo, z: Area) {
    if (let image = app.vignettes.de(p.chemin)) { pose(c, image, z, 1); return; }
    c.roundRect(z.x, z.y, z.width, z.height, 6, paper());
    if (app.vignettes.estIllisible(p.chemin)) { c.textCenter(z, extension(p.nom()).toUpper(), 18, paleInk()); }
}

// --- Les photos ---

class EcranPhotos {
    private let mois: ScrollList = ScrollList { usesKeys: false };
    private let grille: ScrollList = ScrollList { };
    private var choisie: string = "";           // la rubrique montrée : son titre et l'année
    private var grande: bool = false;

    method oublie() { choisie = ""; grande = false; grille.reset(); mois.reset(); }
    method(bool) estGrande() { return grande; }

    // Ce qui désigne une rubrique, même quand d'autres viennent s'ajouter avant elle.
    private method(string) cleDe(r: Rubrique) { return "${r.titre} ${if (r.estMois) "${r.photos[0].date!.year}" else ""}"; }

    // Celle que l'on montre ; la première tant que l'on n'a rien choisi.
    method(Rubrique?) rubrique(app: App) {
        if (app.rubriques.length == 0) { return null; }
        let rang = max(0, app.rubriques.map(r => cleDe(r)).indexOf(choisie) ?? 0);
        mois.selected = rang;
        return app.rubriques[rang];
    }

    method(Photo?) photo(app: App) {
        let photos = rubrique(app)?.photos ?? [];
        return if (grille.selected >= 0 && grille.selected < photos.length) photos[grille.selected] else null;
    }

    method dessine(app: App) {
        let page = app.page;
        let w = page.window;
        let bas = if (app.estEnLecture() || app.travail != null) 44 else 0;
        let r = rubrique(app);
        let gauche = area(MARGE, HAUT + 16, COTE, w.height - HAUT - 32 - bas);
        let droite = area(MARGE * 2 + COTE, HAUT + 16, w.width - COTE - MARGE * 3, gauche.height);
        page.card(gauche);
        page.card(droite);
        if (r == null) {
            w.textCenter(droite, if (app.estEnLecture()) "Lecture du dossier..." else "Il n'y a pas de photo dans ce dossier.", 18, paleInk());
            return;
        }

        let avant = mois.selected;
        mois.draw(page, gauche.shrunk(6), app.rubriques.length, 34, (c, i, place) => {
            let une = app.rubriques[i];
            c.textIn(place, if (une.estMois) 30 else 12, une.titre, if (une.estMois) 16 else 18, ink());
            c.textRight(place.right() - 10, place.y + (place.height - c.textHeight(14)) / 2, number(une.photos.length), 14, paleInk());
        });
        if (mois.selected != avant && mois.selected >= 0) { choisie = cleDe(app.rubriques[mois.selected]); grille.reset(); return; }

        let titre = if (r.estMois) "${r.titre} ${r.photos[0].date!.year}" else r.titre;
        w.text(droite.x + 18, droite.y + 14, titre, 20, ink());
        w.textRight(droite.right() - 18, droite.y + 17, count(r.photos.length, "photo"), 15, paleInk());
        let z = area(droite.x + 8, droite.y + 50, droite.width - 16, droite.height - 86);
        grille.columns = max(1, floor(z.width / 162));
        let estOuverte = grille.draw(page, z, r.photos.length, 128, (c, i, place) => { vignette(app, c, r.photos[i], place.shrunk(6)); });
        if (let p = photo(app)) { w.textIn(area(z.x, z.bottom() + 4, z.width - 10, 28), z.x + 10, decris(p), 14, paleInk()); }
        else { w.textIn(area(z.x, z.bottom() + 4, z.width - 10, 28), z.x + 10, "Double clic ou Entrée pour voir une photo en grand", 14, paleInk()); }
        if (estOuverte) { grande = true; }
    }

    private method(string) decris(p: Photo) {
        return "${p.nom()}   ·   ${if (let d = p.date) enJour(d) else "sans date"}   ·   ${bytes(p.taille)}   ·   ${shortPath(folderOf(p.chemin))}";
    }

    // Une photo, sur toute la fenêtre.
    method dessineGrande(app: App) {
        let page = app.page;
        let w = page.window;
        let photos = rubrique(app)?.photos ?? [];
        if (grille.selected < 0 || grille.selected >= photos.length) { grande = false; return; }
        let i = grille.selected;
        w.clear(rgb(18, 20, 26));
        let tout = area(0, 0, w.width, w.height - 44);
        if (let image = app.grandes.de(photos[i].chemin)) { pose(w, image, tout, 1); }
        else if (app.grandes.estIllisible(photos[i].chemin)) { w.textCenter(tout, "Cette photo ne s'affiche pas ici.", 18, rgb(170, 176, 190)); }
        else if (let petite = app.vignettes.de(photos[i].chemin)) { pose(w, petite, tout, 8); }
        for (let voisine in [i + 1, i - 1]) { if (voisine >= 0 && voisine < photos.length) { app.grandes.de(photos[voisine].chemin); } }

        w.textIn(area(0, w.height - 44, w.width - 260, 44), 20, decris(photos[i]), 14, rgb(200, 205, 216));
        w.textRight(w.width - 20, w.height - 31, "${number(i + 1)} sur ${number(photos.length)}   ·   Échap pour revenir", 14, rgb(140, 146, 160));
        var voulu = i;
        if (page.wasTyped(Key.Right) || page.wasTyped(Key.Space) || page.wasClicked(area(w.width * 0.66, 0, w.width * 0.34, tout.height))) { voulu++; }
        if (page.wasTyped(Key.Left) || page.wasClicked(area(0, 0, w.width * 0.33, tout.height))) { voulu--; }
        if (page.wasTyped(Key.Home)) { voulu = 0; }
        if (page.wasTyped(Key.End)) { voulu = photos.length - 1; }
        let z = area(0, 0, w.width, w.height - HAUT - 32 - 86);
        if (voulu != i) { grille.select(max(0, min(voulu, photos.length - 1)), 128, z.height); }
        if (w.wasPressed(Key.Escape) || w.wasPressed(Key.Enter)) { grande = false; }
    }
}

// --- Les doublons ---

class EcranDoublons {
    private let liste: ScrollList = ScrollList { };

    method dessine(app: App) {
        let page = app.page;
        let w = page.window;
        let bas = if (app.estEnLecture() || app.travail != null) 44 else 0;
        let enTrop = app.groupes.map(g => g.enTrop()).flatten();
        let z = area(MARGE, HAUT + 72, w.width - 2 * MARGE, w.height - HAUT - 88 - bas);
        page.card(z);
        if (app.groupes.length == 0) {
            w.textCenter(z, if (app.chercheEncore()) "Recherche des doublons..." else "Aucune photo n'est en double.", 18, paleInk());
            return;
        }
        let texte = if (enTrop.length == 0) "Vous gardez tout." else "${count(enTrop.length, "photo")} en trop, ${bytes(enTrop.map(p => p.taille).sum())} : cliquez sur celle à garder.";
        w.textIn(area(MARGE, HAUT + 18, 660, 38), MARGE + 4, texte, 17, ink());
        let peut = enTrop.length > 0 && app.travail == null;
        if (page.button(area(w.width - MARGE - 330, HAUT + 18, 330, 38), "Mettre ${if (enTrop.length > 1) "les ${number(enTrop.length)} autres" else "l'autre"} à la corbeille", if (peut) Style.Danger else Style.Plain) && peut) {
            app.boite = BoiteCorbeille(app.groupes);
        }
        let dedans = z.shrunk(6);
        liste.draw(page, dedans, app.groupes.length, 184, (c, i, place) => { groupe(app, c, app.groupes[i], place, dedans); });
    }

    // Les copies d'une photo, côte à côte. `dedans` : où est la liste dans la fenêtre, pour savoir où l'on clique.
    private method groupe(app: App, c: Canvas, g: Groupe, place: Area, dedans: Area) {
        let page = app.page;
        let estDans = (z: Area) => page.wasClicked(area(dedans.x + z.x, dedans.y + z.y, z.width, z.height)) && page.window.mouseY >= dedans.y && page.window.mouseY < dedans.bottom();
        c.line(place.x + 10, place.bottom(), place.right() - 10, place.bottom(), 1, outline());
        let jour = if (let d = g.photos[g.gardee].date) enJour(d) else "sans date";
        c.textIn(area(place.x, place.y + 8, 600, 22), place.x + 14, "${g.photos.length} fois la même   ·   ${bytes(g.photos[0].taille)}   ·   ${jour}", 14, paleInk());

        let tout = area(place.right() - 130, place.y + 6, 118, 26);
        c.roundRect(tout.x, tout.y, tout.width, tout.height, 13, if (g.estIgnore) accent() else outline());
        if (!g.estIgnore) { c.roundRect(tout.x + 1, tout.y + 1, tout.width - 2, tout.height - 2, 12, Color.White); }
        c.textCenter(tout, "Tout garder", 14, if (g.estIgnore) Color.White else ink());
        if (estDans(tout)) { g.estIgnore = !g.estIgnore; }

        let montrees = min(g.photos.length, 5);
        let largeur = (place.width - 20) / 5;
        for (let i in 0..<montrees) {
            let z = area(place.x + 10 + i * largeur, place.y + 38, largeur - 8, 140);
            let estGardee = i == g.gardee || g.estIgnore;
            if (estGardee) { c.roundRect(z.x, z.y, z.width, z.height, 8, paleAccent()); }
            vignette(app, c, g.photos[i], area(z.x + 6, z.y + 6, z.width - 12, 88));
            let reste = g.photos.length - montrees;
            c.textIn(area(z.x, z.y + 96, z.width - 6, 20), z.x + 6, g.photos[i].nom(), 14, ink());
            let detail = if (i == montrees - 1 && reste > 0) "et ${count(reste, "autre")}" else shortPath(folderOf(g.photos[i].chemin));
            c.textIn(area(z.x, z.y + 115, z.width - 6, 20), z.x + 6, detail, 12, if (estGardee) accent() else paleInk());
            if (estDans(z)) { g.gardee = i; g.estIgnore = false; }
        }
    }
}
