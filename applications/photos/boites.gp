// Les boîtes de dialogue : ce que l'on confirme avant de toucher aux fichiers.
import app;
import doublons;
import elements;
import french;
import paths;
import photo;
import reglages;
import travail;

interface Boite {
    // Dessine la boîte, et fait ce que l'on décide. Faux quand elle se ferme.
    method(bool) dessine(app: App);
}

private method(Area) cadre(app: App, largeur: double, hauteur: double) {
    let w = app.page.window;
    w.rect(0, 0, w.width, w.height, rgb(20, 24, 32, 110));
    let z = area((w.width - largeur) / 2, (w.height - hauteur) / 2, largeur, hauteur);
    app.page.card(z);
    return z;
}

class BoiteRanger implements Boite {
    private var destination: string;
    private var deplace: bool = false;
    private let places: string[] = [];      // « 2026/2026-12 », sans répétition
    private let nombres: int[string] = [];

    constructor(app: App) {
        destination = shortPath(app.reglages.destination ?? app.dossier ?? "");
        for (let r in app.rubriques) {          // déjà dans l'ordre
            if (r.estMois || r.photos[0].date == null) { places.push(placeDe(r.photos[0])); nombres[placeDe(r.photos[0])] = r.photos.length; }
        }
    }

    method(bool) dessine(app: App) {
        let page = app.page;
        let w = page.window;
        let z = cadre(app, 620, 452);
        let x = z.x + 28;
        let interieur = z.width - 56;
        w.text(x, z.y + 24, "Ranger ${count(app.lecture?.photos.length ?? 0, "photo")} par mois", 22, ink());

        w.text(x, z.y + 72, "Dans ce dossier", 14, paleInk());
        destination = page.field(x, z.y + 92, interieur - 118, destination, "~/Images");
        if (page.button(area(z.right() - 28 - 108, z.y + 92, 108, 36), "Choisir", Style.Plain)) {
            try { if (let d = w.chooseFolder()) { destination = shortPath(d); } } catch (e: MediaError) { app.dis(e.message, 10); }
        }

        let montrees = places.slice(0, min(4, places.length));
        for (let i, place in montrees) {
            let y = z.y + 148 + i * 26;
            w.textIn(area(x, y, interieur - 130, 24), x + 10, place, 15, ink());
            w.textRight(x + interieur - 10, y + 3, count(nombres[place]!, "photo"), 15, paleInk());
        }
        let autres = places.length - montrees.length;
        if (autres > 0) { w.text(x + 10, z.y + 148 + 4 * 26, "et ${count(autres, "autre dossier")}", 15, paleInk()); }

        deplace = page.checkBox(x, z.y + 296, "Déplacer les photos, au lieu de les copier", deplace);
        let complete = longPath(destination);
        let ouvert = app.dossier ?? "";
        let estDedans = complete == ouvert || complete.startsWith(if (ouvert == "/") "/" else "${ouvert}/");
        let peut = complete.startsWith("/");
        let avis = if (!peut) "Écrivez un chemin complet, qui commence par / ou par ~." else if (deplace) "Ctrl+Z les remettra où elles étaient." else if (estDedans) "Ce dossier est dans celui que vous rangez : les copies y seront en double." else "Les photos d'origine ne changent pas.";
        w.textIn(area(x, z.y + 326, interieur, 24), x + 30, avis, 14, if (!peut || estDedans && !deplace) danger() else paleInk());

        let y = z.bottom() - 62;
        let droite = z.right() - 28;
        if (page.button(area(droite - 250, y, 110, 38), "Annuler", Style.Plain) || w.wasPressed(Key.Escape)) { return false; }
        if (page.button(area(droite - 130, y, 130, 38), if (deplace) "Déplacer" else "Copier", if (peut) Style.Strong else Style.Plain) && peut) {
            app.commenceRangement(complete, deplace);
            return false;
        }
        return true;
    }
}

class BoiteCorbeille implements Boite {
    private let nombre: int;
    private let octets: int;

    constructor(groupes: Groupe[]) {
        let enTrop = groupes.map(g => g.enTrop()).flatten();
        nombre = enTrop.length;
        octets = enTrop.map(p => p.taille).sum();
    }

    method(bool) dessine(app: App) {
        let page = app.page;
        let w = page.window;
        let z = cadre(app, 560, 236);
        w.text(z.x + 28, z.y + 24, "Mettre ${count(nombre, "photo")} à la corbeille ?", 22, ink());
        w.text(z.x + 28, z.y + 72, "Une copie identique de chacune reste en place : elle est revérifiée", 15, ink());
        w.text(z.x + 28, z.y + 94, "juste avant. ${bytes(octets)} seront libérés en vidant la corbeille.", 15, ink());
        w.text(z.x + 28, z.y + 126, "D'ici là, la corbeille du bureau peut les rendre.", 15, paleInk());
        let y = z.bottom() - 62;
        let droite = z.right() - 28;
        if (page.button(area(droite - 320, y, 110, 38), "Annuler", Style.Plain) || w.wasPressed(Key.Escape)) { return false; }
        if (page.button(area(droite - 200, y, 200, 38), "Mettre à la corbeille", Style.Danger)) { app.commenceCorbeille(); return false; }
        return true;
    }
}
