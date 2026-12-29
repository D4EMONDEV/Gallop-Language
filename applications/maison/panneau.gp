// À droite du plan : ce que l'on a choisi, et ses réglages.
import atelier;
import catalogue;
import dessin;
import dossier;
import elements;
import modele;
import murs;
import plan;
import soleil;

private let MARGE = 20.0;

// Une glissière : la valeur que montre la souris, ou celle d'avant.
class Glissiere {
    private var estTenue: bool = false;

    method(double) dessine(page: Page, z: Area, valeur: double, min: double, max: double) {
        let w = page.window;
        let y = z.y + z.height / 2;
        if (w.wasClicked() && page.isOver(z)) { estTenue = true; }
        if (!w.isMouseDown()) { estTenue = false; }
        let part = if (estTenue) borne((w.mouseX - z.x - 9) / (z.width - 18)) else borne((valeur - min) / (max - min));
        let x = z.x + 9 + part * (z.width - 18);
        w.roundRect(z.x, y - 3, z.width, 6, 3, outline());
        w.roundRect(z.x, y - 3, x - z.x, 6, 3, accent());
        w.circle(x, y, 9, accent());
        w.circle(x, y, if (estTenue || page.isOver(z)) 5 else 6.5, Color.White);
        return if (estTenue) min + part * (max - min) else valeur;
    }
}
private method(double) borne(x: double) { return if (x < 0) 0 else if (x > 1) 1 else x; }

// Ce que le panneau ne sait pas faire lui-même.
enum Demande { Rien, Visiter(salle: Salle), EnregistrerLePlan }

class Panneau {
    let dossier: Dossier;
    let atelier: Atelier;
    private var demande: Demande = Demande.Rien;
    private let ecrits: string[string] = [];        // ce que l'on est en train d'écrire dans chaque champ
    private var attente: (() => void)? = null;      // ce qu'il faudra en faire
    private var rayon: int = 0;
    private let vignettes: Canvas[string] = [];
    private let boussole: Glissiere = Glissiere { };
    private var z: Area = area(0, 0, 0, 0);
    private var y: double = 0;                      // là où se dessine la suite

    method(Demande) dessine(page: Page, zone: Area) {
        demande = Demande.Rien;
        z = zone;
        y = zone.y + 18;
        let w = page.window;
        w.rect(zone.x, zone.y, zone.width, zone.height, Color.White);
        w.line(zone.x, zone.y, zone.x, zone.bottom(), 1, outline());
        let a = atelier;
        match (a.outil) {
            Choisir => choix(page, a);
            Piece => { titre(page, "Dessiner une pièce"); mots(page, ["Tirez un rectangle sur la feuille. Il se colle aux murs déjà là : deux pièces voisines partagent le leur.", "Ses mesures exactes se règlent ensuite, ici, en la choisissant."]); }
            Mur => { titre(page, "Tracer un mur"); mots(page, ["Un clic à chaque bout. Le mur suivant part de là où l'on s'est arrêté.", "Pour un mur exact, tapez sa longueur, comme 3,20, puis Entrée.", "Majuscule : sans angle droit.", "Échap : s'arrêter là."]); }
            Porte => { titre(page, "Poser une porte"); largeurs(page, a, [73, 83, 93, 140]); mots(page, ["Cliquez sur un mur, du côté où elle s'ouvrira."]); }
            Fenetre => {
                titre(page, "Poser une fenêtre");
                let k = page.tabs(z.x + MARGE - 14, y, 34, ["Fenêtre", "Baie vitrée"], if (a.ouverture.genre is Baie) 1 else 0);
                y += 48;
                if (k != (if (a.ouverture.genre is Baie) 1 else 0)) { let g = if (k == 1) Genre.Baie else Genre.Fenetre; a.ouverture = Ouverture { genre: g, place: 0, largeur: largeurHabituelle(g) }; }
                largeurs(page, a, if (a.ouverture.genre is Baie) [160, 180, 240, 300] else [60, 100, 120, 140]);
                mots(page, ["Cliquez sur un mur."]);
            }
            Meuble => catalogue(page, a);
        }
        return demande;
    }

    // --- Morceaux ---

    private method titre(page: Page, texte: string) {
        page.window.text(z.x + MARGE, y, page.window.fitText(texte, 20, z.width - 2 * MARGE), 20, ink());
        y += 38;
    }
    // Un paragraphe par texte, coupé là où la place manque.
    private method mots(page: Page, textes: string[]) {
        let w = page.window;
        for (let t in textes) {
            var ligne = "";
            for (let mot in t.split(' ')) {
                let essai = if (ligne == "") mot else "${ligne} ${mot}";
                if (w.textWidth(essai, 14) <= z.width - 2 * MARGE) { ligne = essai; continue; }
                w.text(z.x + MARGE, y, ligne, 14, paleInk());
                y += 19;
                ligne = mot;
            }
            w.text(z.x + MARGE, y, ligne, 14, paleInk());
            y += 28;
        }
    }
    private method etiquette(page: Page, texte: string) { page.window.text(z.x + MARGE, y, texte, 13, paleInk()); y += 19; }
    private method ligne(page: Page, nom: string, valeur: string) {
        page.window.text(z.x + MARGE, y, nom, 15, paleInk());
        page.window.textRight(z.right() - MARGE, y, valeur, 15, ink());
        y += 26;
    }
    private method(bool) bouton(page: Page, texte: string, style: Style) {
        let b = page.button(area(z.x + MARGE, y, z.width - 2 * MARGE, 34), texte, style);
        y += 42;
        return b;
    }

    // Au début de chaque image. Une longueur vaut quand on a fini de l'écrire : Entrée, ou un clic ailleurs, même s'il choisit autre chose.
    method valide(w: Window) {
        if (!w.wasPressed(Key.Enter) && !w.wasClicked() && w.isTyping()) { return; }
        let fais = attente;
        attente = null;
        ecrits.clear();
        if (fais != null) { fais(); }
    }

    // Une longueur, que l'on écrit en mètres.
    private method mesure(page: Page, cle: string, x: double, large: double, nom: string, cm: int, mini: int, maxi: int, change: (int) => void) {
        let w = page.window;
        w.text(x, y, nom, 13, paleInk());
        let montre = ecrits[cle] ?? enChiffres(cm / 100.0);
        let ecrit = page.field(x, y + 19, large, montre, "");
        if (ecrit != montre) { ecrits[cle] = ecrit; }
        let texte = ecrits[cle] ?? return;
        attente = () => {
            let n = texte.replace(",", ".").replace("m", "").trim().toDouble() ?? { dossier.dis("« ${texte} » n'est pas une longueur en mètres", 4); return; };
            let voulu = round(n * 100);
            if (voulu < mini || voulu > maxi) { dossier.dis("Entre ${enMetres(mini)} et ${enMetres(maxi)}", 4); return; }
            if (voulu != cm) { change(voulu); }
        };
    }

    private method largeurs(page: Page, a: Atelier, toutes: int[]) {
        etiquette(page, "Largeur");
        let l = (z.width - 2 * MARGE - 18) / 4;
        for (let i, n in toutes) { if (page.button(area(z.x + MARGE + i * (l + 6), y, l, 34), enMetres(n).replace(" m", ""), if (a.ouverture.largeur == n) Style.Strong else Style.Plain)) { a.ouverture.largeur = n; } }
        y += 50;
    }

    // --- Ce que l'on a choisi ---

    private method choix(page: Page, a: Atelier) {
        let m = dossier.maison;
        match (a.choix) {
            Rien => laMaison(page);
            UneSalle(la) => { if (let s = a.salle()) { laSalle(page, s); } else { laMaison(page); } }
            UnMur(rang) => { if (rang < m.murs.length) { leMur(page, rang); } }
            UneOuverture(mur, rang) => { if (mur < m.murs.length && rang < m.murs[mur].ouvertures.length) { lOuverture(page, mur, rang); } }
            UnMeuble(rang) => { if (rang < m.meubles.length) { leMeuble(page, rang); } }
        }
    }

    private method laMaison(page: Page) {
        let m = dossier.maison;
        let w = page.window;
        etiquette(page, "Nom");
        let nom = page.field(z.x + MARGE, y, z.width - 2 * MARGE, m.nom, "Ma maison");
        if (nom != m.nom) { dossier.change("Nom changé", "nom", () => { dossier.maison.nom = nom; }); }
        y += 52;
        ligne(page, "Surface", "${enChiffres(dossier.plan.salles.map(s => s.surface()).sum())} m²");
        mesure(page, "plafond", z.x + MARGE, 110, "Sous le plafond", m.hauteur, 200, 600, n => dossier.change("Hauteur changée", "", () => { dossier.maison.hauteur = n; }));
        // La ville et le nord décident du soleil.
        let tous = villes();
        let rang = tous.map(v => v.nom).indexOf(m.ville) ?? 0;
        w.text(z.x + 146, y, "Ville, pour le soleil", 13, paleInk());
        let change = (de: int) => { let v = tous[(rang + de + tous.length) % tous.length].nom; dossier.change("Le soleil est celui de ${v}", "ville", () => { dossier.maison.ville = v; }); };
        if (page.button(area(z.x + 146, y + 19, 26, 36), "‹", Style.Plain)) { change(-1); }
        if (page.button(area(z.right() - MARGE - 26, y + 19, 26, 36), "›", Style.Plain)) { change(1); }
        w.textCenter(area(z.x + 172, y + 19, z.right() - MARGE - 26 - z.x - 172, 36), m.ville, 14, ink());
        y += 70;
        ligne(page, "Le nord", motsDuNord(m.nord));
        let nord = round(boussole.dessine(page, area(z.x + MARGE, y - 4, z.width - 2 * MARGE, 24), (m.nord + 180) % 360, 0, 355) / 5) * 5;
        if ((nord + 180) % 360 != m.nord) { dossier.change("Nord tourné", "nord", () => { dossier.maison.nord = (nord + 180) % 360; }); }
        y += 36;
        if (dossier.plan.salles.length > 0) {
            etiquette(page, "Pièces");
            for (let s in dossier.plan.salles) {
                if (y > z.bottom() - 100) { break; }
                let b = area(z.x + 8, y - 3, z.width - 16, 26);
                if (page.isOver(b)) { w.roundRect(b.x, b.y, b.width, b.height, 6, paper()); }
                w.text(z.x + MARGE, y, s.piece.nom, 15, ink());
                w.textRight(z.right() - MARGE, y, "${enChiffres(s.surface())} m²", 15, paleInk());
                if (page.wasClicked(b)) { atelier.choix = Choix.UneSalle(arrondi(s.milieu)); }
                y += 26;
            }
        }
        y = z.bottom() - 90;
        if (bouton(page, "Enregistrer le plan en image", Style.Plain)) { demande = Demande.EnregistrerLePlan; }
        if (bouton(page, "Tout effacer", Style.Plain)) { dossier.effaceTout(); atelier.vue.cadre(dossier.maison); }
    }

    private method laSalle(page: Page, s: Salle) {
        titre(page, "Pièce");
        // Le premier changement l'écrit dans la maison : elle n'a, avant cela, que son nom de départ.
        let change = (texte: string, cle: string, fais: (int) => void) => dossier.change(texte, cle, () => fais(dossier.maison.pieceDe(s)));
        let nom = page.field(z.x + MARGE, y, z.width - 2 * MARGE, s.piece.nom, "Salon, chambre...");
        if (nom != s.piece.nom) { change("Nom changé", "nom ${s.piece.la}", i => { dossier.maison.pieces[i].nom = nom; }); }
        y += 48;
        ligne(page, "Surface", "${enChiffres(s.surface())} m²");
        if (let c = s.cotes()) {
            let large = (z.width - 2 * MARGE - 12) / 2;
            mesure(page, "largeur", z.x + MARGE, large, "Largeur, en mètres", round(c.x), 50, 3000, n => pousse(s, true, n - round(c.x)));
            mesure(page, "longueur", z.x + MARGE + large + 12, large, "Longueur, en mètres", round(c.y), 50, 3000, n => pousse(s, false, n - round(c.y)));
            y += 66;
        }
        etiquette(page, "Sol");
        let sols = [Sol.Parquet, Sol.Carrelage, Sol.Moquette, Sol.Beton];
        let noms = sols.map(x => nomDuSol(x));
        let actuel = sols.indexOf(s.piece.sol) ?? 0;
        let k = page.chips(z.x + MARGE, y, z.width - 2 * MARGE, noms, [rgb(196, 152, 104), rgb(150, 176, 200), rgb(150, 138, 160), rgb(150, 152, 154)], actuel);
        if (k != actuel) { change("${noms[k]} posé", "", i => { dossier.maison.pieces[i].sol = sols[k]; }); }
        y += page.chipsHeight(z.width - 2 * MARGE, noms) + 14;
        etiquette(page, "Murs");
        let t = page.chips(z.x + MARGE, y, z.width - 2 * MARGE, TEINTES.copy(), (0..<TEINTES.length).toArray().map(i => if (i == 0) rgb(206, 208, 212) else teinte(i)), s.piece.teinte);
        if (t != s.piece.teinte) { change("Murs repeints", "", i => { dossier.maison.pieces[i].teinte = t; }); }
        y = z.bottom() - 90;
        if (bouton(page, "La visiter en 3D", Style.Strong)) { demande = Demande.Visiter(s); }
        if (bouton(page, "Supprimer la pièce", Style.Plain)) { atelier.supprime(); }
    }

    // Élargit une pièce rectangulaire : son mur de droite, ou celui du bas, avance d'autant.
    private method pousse(s: Salle, estLarge: bool, ecart: int) {
        let loin = (b: Bord) => if (estLarge) b.de.x + b.vers.x else b.de.y + b.vers.y;
        var trouve: Bord? = null;
        for (let b in s.contour.bords) { if (b.mur >= 0 && (trouve == null || loin(b) > loin(trouve))) { trouve = b; } }
        let mur = (trouve ?? return).mur;
        dossier.change("Pièce agrandie", "", () => { dossier.maison.deplaceMur(mur, if (estLarge) ecart else 0, if (estLarge) 0 else ecart); });
        if (ecart < 0) { dossier.dis("Pièce réduite", 3); }
    }

    private method leMur(page: Page, rang: int) {
        let m = dossier.maison.murs[rang];
        titre(page, "Mur");
        ligne(page, "Longueur", enMetres(m.longueur()));
        ligne(page, "Épaisseur", "${dossier.plan.epaisseurs[rang]} cm");
        mots(page, ["Tirez-le pour le déplacer, ou tirez l'un de ses bouts."]);
        y = z.bottom() - 48;
        if (bouton(page, "Supprimer le mur", Style.Plain)) { atelier.supprime(); }
    }

    private method lOuverture(page: Page, mur: int, rang: int) {
        let o = dossier.maison.murs[mur].ouvertures[rang];
        titre(page, nomDuGenre(o.genre));
        let remplace = (texte: string, n: Ouverture) => dossier.change(texte, "", () => { dossier.maison.murs[mur].ouvertures[rang] = n; });
        let libre = dossier.plan.libre(mur);
        mesure(page, "largeur", z.x + MARGE, 110, "Largeur, en mètres", o.largeur, 40, max(41, floor(libre.y - libre.x) - 4), n => remplace("Largeur changée", o with { largeur: n }));
        y += 70;
        if (o.genre is Porte) {
            if (bouton(page, "Ouvrir de l'autre côté", Style.Plain)) { remplace("Porte retournée", o with { autreCote: !o.autreCote }); }
            if (bouton(page, "Changer les gonds de bout", Style.Plain)) { remplace("Porte retournée", o with { autreSens: !o.autreSens }); }
        } else {
            let k = page.tabs(z.x + MARGE - 14, y, 34, ["Fenêtre", "Baie vitrée"], if (o.genre is Baie) 1 else 0);
            if (k != (if (o.genre is Baie) 1 else 0)) { remplace(if (k == 1) "Baie vitrée" else "Fenêtre", o with { genre: if (k == 1) Genre.Baie else Genre.Fenetre }); }
        }
        y = z.bottom() - 48;
        if (bouton(page, "Supprimer", Style.Plain)) { atelier.supprime(); }
    }

    private method leMeuble(page: Page, rang: int) {
        let m = dossier.maison.meubles[rang];
        titre(page, m.sorte);
        let change = (texte: string, n: Meuble) => dossier.change(texte, "", () => { dossier.maison.meubles[rang] = n; });
        let l = (z.width - 2 * MARGE - 16) / 3;
        mesure(page, "largeur", z.x + MARGE, l, "Largeur", m.largeur, 10, 600, n => change("Largeur changée", m with { largeur: n }));
        mesure(page, "profondeur", z.x + MARGE + l + 8, l, "Profondeur", m.profondeur, 10, 600, n => change("Profondeur changée", m with { profondeur: n }));
        mesure(page, "hauteur", z.x + MARGE + 2 * (l + 8), l, "Hauteur", m.hauteur, 1, 400, n => change("Hauteur changée", m with { hauteur: n }));
        y += 68;
        if (let modele = dossier.magasin.modele(m.sorte) && modele.coloris.length > 1) {
            etiquette(page, "Couleur");
            let noms = modele.coloris.map(c => c.nom);
            let k = page.chips(z.x + MARGE, y, z.width - 2 * MARGE, noms, modele.coloris.map(c => if (c.couleur.red() > 225) c.couleur.ton(0.86) else c.couleur), m.couleur);
            if (k != m.couleur) { change("Couleur changée", m with { couleur: k }); }
            y += page.chipsHeight(z.width - 2 * MARGE, noms) + 18;
        }
        let moitie = (z.width - 2 * MARGE - 10) / 2;
        if (page.button(area(z.x + MARGE, y, moitie, 34), "Tourner (R)", Style.Plain)) { atelier.tourne(90); }
        if (page.button(area(z.x + MARGE + moitie + 10, y, moitie, 34), "Copier", Style.Plain)) { atelier.copie(); }
        y += 46;
        mots(page, ["Majuscule et R : de 15 degrés seulement.", "Majuscule en le tirant : il reste où vous le lâchez.", "Flèches : de 5 cm."]);
        y = z.bottom() - 48;
        if (bouton(page, "Supprimer", Style.Plain)) { atelier.supprime(); }
    }

    // --- Le catalogue ---

    private method catalogue(page: Page, a: Atelier) {
        let w = page.window;
        // Quatre rayons côte à côte.
        let part = (z.width - 2 * MARGE - 12) / 4;
        for (let i, nom in RAYONS) {
            let b = area(z.x + MARGE + i * (part + 4), y - 6, part, 32);
            if (i == rayon) { w.roundRect(b.x, b.y, b.width, b.height, 8, paleAccent()); }
            w.textCenter(b, nom, 14, if (i == rayon) accent() else if (page.isOver(b)) ink() else paleInk());
            if (page.wasClicked(b)) { rayon = i; }
        }
        y += 40;
        let l = (z.width - 2 * MARGE - 10) / 2;
        let ceux = dossier.magasin.modeles.filter(m => m.rayon == RAYONS[rayon]);
        for (let i, m in ceux) {
            let c = area(z.x + MARGE + i % 2 * (l + 10), y + i / 2 * 108, l, 100);
            let estPris = (a.enMain?.sorte ?? "") == m.nom;
            w.roundRect(c.x, c.y, c.width, c.height, 8, if (estPris) accent() else outline());
            w.roundRect(c.x + 1, c.y + 1, c.width - 2, c.height - 2, 7, if (estPris) paleAccent() else if (page.isOver(c)) paper() else Color.White);
            w.image(vignette(m, round(l) - 8), c.x + 4, c.y + 6);
            w.textCenter(area(c.x, c.bottom() - 27, c.width, 22), w.fitText(m.nom, 13, c.width - 8), 13, ink());
            if (page.wasClicked(c)) { a.choisisUnMeuble(m); }
        }
        y = z.bottom() - 54;
        mots(page, if (a.enMain == null) ["Choisissez un meuble, puis sa place."] else ["Cliquez sur le plan pour le poser. R : le tourner. Échap : finir."]);
    }

    // Ce meuble vu d'en haut, en petit. Il ne se dessine qu'une fois.
    private method(Canvas) vignette(m: Modele, large: int) {
        if (let deja = vignettes[m.nom]) { return deja; }
        let c = Canvas(large, 66);
        let v = Vue { zone: area(0, 0, large, 66), echelle: min(min((large - 16.0) / m.largeur, 58.0 / m.profondeur), 0.62) };
        Dessin { toile: c, vue: v, magasin: dossier.magasin }.meuble(Meuble { sorte: m.nom, x: 0, y: 0, largeur: m.largeur, profondeur: m.profondeur, hauteur: m.hauteur }, false);
        vignettes[m.nom] = c;
        return c;
    }
}

private method(string) motsDuNord(angle: int) {
    return match ((angle + 22) / 45 % 8) { 0 => "en haut"; 1 => "en haut à droite"; 2 => "à droite"; 3 => "en bas à droite"; 4 => "en bas"; 5 => "en bas à gauche"; 6 => "à gauche"; else => "en haut à gauche"; };
}
