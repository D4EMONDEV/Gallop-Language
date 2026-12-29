// L'application : le plan, la visite et la photo, ce que l'on peut annuler, et le soleil.
import atelier;
import dessin;
import dossier;
import elements;
import panneau;
import plan;
import scene;
import soleil;
import visite;
import volume;

private let HAUT = 64.0;            // la barre du haut, et celle du bas
private let COTE = 300.0;           // les réglages, à droite
let PHOTO_LARGE = 1280;
let PHOTO_HAUTE = 720;

let MOMENTS = ["Aujourd'hui", "21 mars", "21 juin", "21 décembre"];

class App {
    let page: Page;
    let dossier: Dossier;
    let calendrier: () => DateTime;         // donne l'heure qu'il est
    let atelier: Atelier;
    let panneau: Panneau;
    var visite: Visite? = null;             // null : on est sur le plan
    var photo: Photo? = null;
    var minutes: int;                       // l'heure du soleil
    var moment: int = 0;                    // son rang dans MOMENTS
    private var tour: int = 0;
    private let glissiere: Glissiere = Glissiere { };
    private var images: Images? = null;
    private var ecran3d: Canvas? = null;
    private var scene: Scene? = null;
    private var vu: string = "";            // ce que montre l'écran en 3D : inutile de le redessiner s'il n'a pas changé
    private var sourisX: int = 0;
    private var sourisY: int = 0;
    private var estTenu: bool = false;      // la souris tourne la tête
    private var bouge: bool = false;

    constructor(page: Page, dossier: Dossier, calendrier: () => DateTime) {
        this.page = page;
        this.dossier = dossier;
        this.calendrier = calendrier;
        let t = calendrier();
        minutes = (t.hour * 60 + t.minute) / 10 * 10;
        atelier = Atelier { dossier: dossier, vue: Vue { zone: area(0, HAUT, page.window.width - COTE, page.window.height - 2 * HAUT) } };
        panneau = Panneau { dossier: dossier, atelier: atelier };
        atelier.vue.cadre(dossier.maison);
        // La nuit, une maison ne se voit pas : on commence en plein jour.
        if (soleil().hauteur < 5) { minutes = 13 * 60; }
    }

    method(Soleil) soleil() { return soleilDe(villeDe(dossier.maison.ville), instant()); }

    // Le jour et l'heure du soleil.
    method(DateTime) instant() {
        let t = calendrier();
        let jour = match (moment) { 1 => date(t.year, 3, 21); 2 => date(t.year, 6, 21); 3 => date(t.year, 12, 21); else => date(t.year, t.month, t.day); };
        return jour.addMinutes(minutes);
    }

    method enregistreLePlan() {
        try {
            if (let chemin = page.window.chooseNewFile("${dossier.maison.nom}.png")) { feuille(dossier.maison, 1800, 1300).save(chemin); dossier.dis("Écrit dans ${chemin}", 5); }
        } catch (e: MediaError) { dossier.dis(e.message, 10); }
    }

    // --- En 3D ---

    // Entre dans cette salle, ou dans la plus grande.
    method visiteDans(s: Salle?) {
        if (dossier.plan.salles.length == 0) { dossier.dis("Dessinez d'abord une pièce", 3); return; }
        try {
            let i = images ?? Images { };
            images = i;
            let v = Visite(dossier.plan, dossier.magasin, i, s);
            if (scene == null) {
                let w = page.window;
                // Autant de pixels que l'écran en montre.
                let net = double(w.realWidth()) / w.width;
                let c = Canvas(round(w.width * net), round((w.height - 2 * HAUT) * net));
                ecran3d = c;
                scene = Scene(c);
            }
            visite = v;
            vu = "";
        } catch (e: SceneError) { dossier.dis("Pas de 3D ici : ${e.message}", 10); }
    }

    method reviens() { visite = null; photo = null; scene?.background = Color.Black; vu = ""; }

    method photographie() {
        if (visite == null) { visiteDans(atelier.salle()); }
        let v = visite ?? return;
        try { photo = Photo(v, instant(), PHOTO_LARGE, PHOTO_HAUTE); } catch (e: SceneError) { dossier.dis(e.message, 10); }
    }

    private method(Area) grande() { return area(0, HAUT, page.window.width, page.window.height - 2 * HAUT); }

    private method montreLaVisite(v: Visite) {
        let w = page.window;
        let z = grande();
        let c = ecran3d ?? return;
        let s = scene ?? return;
        if (w.wasClicked() && page.isOver(z)) { estTenu = true; }
        if (!w.isMouseDown()) { estTenu = false; }
        let dx = if (estTenu) w.mouseX - sourisX else 0;
        let dy = if (estTenu) w.mouseY - sourisY else 0;
        sourisX = w.mouseX;
        sourisY = w.mouseY;
        bouge = page.isActive && v.avance(w, w.elapsed, dx, dy);
        let voulu = "${v.vue()} ${instant()}";
        if (voulu != vu) { vu = voulu; try { v.dessine(s, instant()); } catch (e: SceneError) { reviens(); dossier.dis(e.message, 10); return; } }
        w.image(c, z.x, z.y, z.width, z.height);
    }

    private method montreLaPhoto(p: Photo) {
        let w = page.window;
        let z = grande();
        w.rect(z.x, z.y, z.width, z.height, rgb(24, 26, 32));
        p.avance(0.05);
        let k = min((z.width - 80) / PHOTO_LARGE, (z.height - 40) / PHOTO_HAUTE);
        w.image(p.image, z.x + (z.width - PHOTO_LARGE * k) / 2, z.y + 20, PHOTO_LARGE * k, PHOTO_HAUTE * k);
    }

    // --- L'écran ---

    method dessine() {
        let w = page.window;
        page.begin();
        raccourcis();
        if (let p = photo) { montreLaPhoto(p); }
        else if (let v = visite) { montreLaVisite(v); }
        else {
            panneau.valide(w);
            if (dossier.tour != tour) { tour = dossier.tour; atelier.oublie(); }
            // Ce que l'on fait d'abord, ce que l'on voit ensuite : l'image a toujours ce que la souris vient de faire.
            atelier.agis(page);
            atelier.dessine(page);
            leCiel();
            match (panneau.dessine(page, area(w.width - COTE, HAUT, COTE, w.height - 2 * HAUT))) {
                Rien => {}
                Visiter(salle) => visiteDans(salle);
                EnregistrerLePlan => enregistreLePlan();
            }
        }
        barreDuHaut();
        barreDuBas();
        if (let mots = dossier.aDire()) { bandeau(mots); }
        if (!w.isMouseDown()) { dossier.veille(); }
    }

    // Combien de temps rien ne changera sans que l'on touche à rien.
    method(double) repos() { return if (bouge || !(photo?.estFinie() ?? true)) 0 else 0.4; }

    private method bandeau(texte: string) {
        let w = page.window;
        let large = if (visite == null) w.width - COTE else double(w.width);
        let mots = w.fitText(texte, 15, large - 80);
        let l = w.textWidth(mots, 15) + 36;
        let b = area((large - l) / 2, w.height - HAUT - 50, l, 34);
        w.roundRect(b.x, b.y, b.width, b.height, 17, ink());
        w.textCenter(b, mots, 15, Color.White);
    }

    private method raccourcis() {
        let w = page.window;
        if (!w.isDown(Key.Control) || w.isTyping() || visite != null) { return; }
        if (w.wasTyped(Key.Z)) { dossier.annule(); }
        if (w.wasTyped(Key.Y)) { dossier.refais(); }
        if (w.wasTyped(Key.D)) { atelier.copie(); }
    }

    private method barreDuHaut() {
        let w = page.window;
        w.rect(0, 0, w.width, HAUT, Color.White);
        w.line(0, HAUT, w.width, HAUT, 1, outline());
        if (let p = photo) {
            w.text(20, 21, if (p.estFinie()) "La photo est finie" else if (p.rayons == 0) "La photo commence..." else "La photo se précise : ${p.rayons} rayon${if (p.rayons > 1) "s" else ""} par point${attente(p)}", 17, ink());
            if (page.button(area(w.width - 300, 14, 130, 36), "Enregistrer", Style.Strong)) { enregistre(p); }
            if (page.button(area(w.width - 160, 14, 140, 36), "Fermer la photo", Style.Plain) || page.wasTyped(Key.Escape)) { photo = null; vu = ""; }
            return;
        }
        if (let v = visite) {
            let k = page.tabs(14, 14, 36, ["À pied", "D'en haut"], if (v.estMaquette) 1 else 0);
            v.estMaquette = k == 1;
            let aide = if (v.estMaquette) "Tirez pour tourner autour, molette pour approcher" else "Flèches ou ZQSD pour marcher, tirez l'image pour regarder, Majuscule pour aller vite";
            w.text(230, 23, w.fitText(aide, 14, w.width - 430), 14, paleInk());
            if (page.button(area(w.width - 180, 14, 160, 36), "Revenir au plan", Style.Strong) || page.wasTyped(Key.Escape)) { reviens(); }
            return;
        }
        let outils = [Outil.Choisir, Outil.Piece, Outil.Mur, Outil.Porte, Outil.Fenetre, Outil.Meuble];
        let actuel = outils.indexOf(atelier.outil) ?? 0;
        let k = page.tabs(14, 14, 36, ["Choisir", "Pièce", "Mur", "Porte", "Fenêtre", "Meuble"], actuel);
        if (k != actuel) { atelier.prends(outils[k]); }
        if (page.button(area(w.width - COTE - 210, 14, 90, 36), "Annuler", Style.Plain)) { dossier.annule(); }
        if (page.button(area(w.width - COTE - 112, 14, 90, 36), "Refaire", Style.Plain)) { dossier.refais(); }
        if (page.button(area(w.width - COTE + 20, 14, COTE - 40, 36), "Visiter en 3D", Style.Strong)) { visiteDans(atelier.salle()); }
    }

    private method(string) attente(p: Photo) {
        let s = p.reste();
        return if (p.rayons < 2) "" else if (s <= 0) ", elle est déjà belle" else if (s < 90) ", belle dans ${max(1, round(s / 10)) * 10} secondes" else ", belle dans ${round(s / 60)} minutes";
    }

    private method enregistre(p: Photo) {
        try { if (let chemin = page.window.chooseNewFile("${dossier.maison.nom}.png")) { p.image.save(chemin); dossier.dis("Écrit dans ${chemin}", 5); } }
        catch (e: MediaError) { dossier.dis(e.message, 10); }
    }

    private method barreDuBas() {
        let w = page.window;
        let y = w.height - HAUT;
        w.rect(0, y, w.width, HAUT, Color.White);
        w.line(0, y, w.width, y, 1, outline());
        page.isActive = photo == null;
        w.text(20, y + 22, "Soleil", 16, paleInk());
        let voulu = round(glissiere.dessine(page, area(76, y + 18, 380, 28), minutes, 0, 1430) / 10) * 10;
        if (voulu != minutes) { minutes = voulu; }
        w.text(474, y + 20, "${minutes / 60} h ${(minutes % 60).alignRight(2, '0')}", 18, ink());
        moment = page.tabs(560, y + 14, 36, MOMENTS.copy(), moment);
        if (page.button(area(w.width - 150, y + 14, 130, 36), "Photo", Style.Strong)) { photographie(); }
        page.isActive = true;
    }

    // En haut à droite du plan : où sont le nord et le soleil.
    private method leCiel() {
        let w = page.window;
        let x = w.width - COTE - 52.0; let y = HAUT + 52;
        w.circle(x, y, 34, rgb(255, 255, 255, 230));
        w.circle(x, y, 34, 1, outline());
        let nord = direction(dossier.maison.nord - 90);
        let cote = nord.cote().fois(6);
        let bout = nord.fois(20);
        w.polygon([x + bout.x, y + bout.y, x + cote.x, y + cote.y, x - cote.x, y - cote.y], danger());
        w.polygon([x - bout.x, y - bout.y, x + cote.x, y + cote.y, x - cote.x, y - cote.y], rgb(206, 210, 220));
        w.text(x + nord.x * 27 - w.textWidth("N", 11) / 2, y + nord.y * 27 - 7, "N", 11, danger());
        let s = soleil();
        if (s.hauteur < 0) { return; }
        let la = direction(dossier.maison.nord + s.cap - 90).fois(34);
        w.circle(x + la.x, y + la.y, 7, rgb(246, 178, 40));
    }
}
