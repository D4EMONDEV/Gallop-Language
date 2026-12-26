// Des éléments de fenêtre : boutons, onglets, cases à cocher, pastilles, champs et listes qui défilent. Comme Window.button, chacun
// se redessine à chaque image et dit aussitôt ce que l'utilisateur en a fait.
//
//     let page = Page(w);
//     while (w.isOpen()) {
//         page.commence();
//         if (page.bouton(zone(20, 20, 120, 36), "Valider", Style.Plein)) { println("Validé"); }
//         w.show();
//         w.waitForInput(0.4);
//     }

// Un rectangle de la fenêtre.
struct Zone {
    x: double;
    y: double;
    largeur: double;
    hauteur: double;

    method(double) droite() { return x + largeur; }
    method(double) bas() { return y + hauteur; }
    method(bool) contient(px: double, py: double) { return px >= x && px < x + largeur && py >= y && py < y + hauteur; }

    // La même, sans ses bords.
    method(Zone) reduite(marge: double) { return zone(x + marge, y + marge, largeur - 2 * marge, hauteur - 2 * marge); }
}

method(Zone) zone(x: double, y: double, largeur: double, hauteur: double) {
    return Zone { x: x, y: y, largeur: largeur, hauteur: hauteur };
}

// --- Couleurs ---

method(Color) papier() { return rgb(244, 245, 248); }
method(Color) encre() { return rgb(32, 38, 50); }
method(Color) encrePale() { return rgb(112, 120, 136); }
method(Color) trait() { return rgb(222, 225, 232); }
method(Color) accent() { return rgb(46, 98, 214); }
method(Color) accentPale() { return rgb(226, 235, 253); }
method(Color) alerte() { return rgb(204, 52, 60); }

// --- Textes, sur une fenêtre ou sur n'importe quel dessin ---

let TAILLE = 16.0;          // celle des textes ordinaires

// Finit en `x`, pour aligner des nombres.
method Canvas.ecrisADroite(x: double, y: double, texte: string, taille: double, couleur: Color) {
    text(x - textWidth(texte, taille), y, texte, taille, couleur);
}

// Au milieu de cette zone.
method Canvas.ecrisAuCentre(z: Zone, texte: string, taille: double, couleur: Color) {
    text(z.x + (z.largeur - textWidth(texte, taille)) / 2, z.y + (z.hauteur - textHeight(taille)) / 2, texte, taille, couleur);
}

// Commence en `x`, au milieu de la hauteur de cette zone, et s'arrête avant son bord droit.
method Canvas.ecrisDans(z: Zone, x: double, texte: string, taille: double, couleur: Color) {
    text(x, z.y + (z.hauteur - textHeight(taille)) / 2, coupe(texte, taille, z.droite() - x), taille, couleur);
}

// Ce texte s'il tient dans cette largeur, ou son début suivi de « … ».
method(string) Canvas.coupe(texte: string, taille: double, largeur: double) {
    if (textWidth(texte, taille) <= largeur) { return texte; }
    var garde = 0;
    var fin = texte.length;
    while (garde < fin) {       // la moitié à chaque fois
        let milieu = (garde + fin + 1) / 2;
        if (textWidth(texte.substring(0, milieu).trim() + "…", taille) > largeur) { fin = milieu - 1; } else { garde = milieu; }
    }
    return if (garde == 0) "" else texte.substring(0, garde).trim() + "…";
}

// --- Page ---

enum Style { Plein, Simple, Danger }

// Une fenêtre, et ce qu'il faut pour y poser des éléments.
class Page {
    let w: Window;
    var estActive: bool = true;     // faux : ses éléments se dessinent sans répondre, par exemple derrière une boîte de dialogue
    private var appuiX: int = -1;   // là où le bouton de la souris s'est enfoncé
    private var appuiY: int = -1;

    constructor(w: Window) { this.w = w; }

    // Au début de chaque image.
    method commence() {
        if (w.wasClicked()) { appuiX = w.mouseX; appuiY = w.mouseY; }
        estActive = true;
        w.clear(papier());
    }

    method(bool) survole(z: Zone) { return estActive && z.contient(w.mouseX, w.mouseY); }
    method(bool) tient(z: Zone) { return w.isMouseDown() && survole(z) && z.contient(appuiX, appuiY); }

    // Un clic vient-il de s'y terminer, après y avoir commencé ?
    method(bool) clique(z: Zone) { return w.wasReleased() && survole(z) && z.contient(appuiX, appuiY); }

    // Une touche qui commande quelque chose : jamais pendant que l'on écrit dans un champ.
    method(bool) touche(key: Key) { return estActive && !w.isTyping() && w.wasTyped(key); }

    // Un rectangle blanc où ranger des éléments.
    method carte(z: Zone) {
        w.roundRect(z.x, z.y, z.largeur, z.hauteur, 10, trait());
        w.roundRect(z.x + 1, z.y + 1, z.largeur - 2, z.hauteur - 2, 9, Color.White);
    }

    // Vrai quand on vient de cliquer dessus.
    method(bool) bouton(z: Zone, texte: string, style: Style) {
        let fort = style != Style.Simple;
        let base = match (style) { Plein => accent(); Danger => alerte(); Simple => Color.White; };
        if (!fort) { w.roundRect(z.x, z.y, z.largeur, z.hauteur, 8, trait()); }
        let bord = if (fort) 0 else 1;
        w.roundRect(z.x + bord, z.y + bord, z.largeur - 2 * bord, z.hauteur - 2 * bord, 8 - bord, base);
        if (survole(z)) { w.roundRect(z.x, z.y, z.largeur, z.hauteur, 8, rgb(0, 0, 0, if (tient(z)) 40 else 16)); }
        w.ecrisAuCentre(z, w.coupe(texte, TAILLE, z.largeur - 8), TAILLE, if (fort) Color.White else encre());
        return clique(z);
    }

    // Des onglets côte à côte ; donne le rang de celui qui est choisi : ecran = page.onglets(20, 10, 36, ["Mois", "Année"], ecran);
    method(int) onglets(x: double, y: double, hauteur: double, noms: string[], actuel: int) {
        var choisi = actuel;
        var gauche = x;
        for (let i, nom in noms) {
            let z = zone(gauche, y, w.textWidth(nom, TAILLE) + 28, hauteur);
            if (i == actuel) { w.roundRect(z.x, z.y, z.largeur, z.hauteur, 8, accentPale()); }
            w.ecrisAuCentre(z, nom, TAILLE, if (i == actuel) accent() else if (survole(z)) encre() else encrePale());
            if (clique(z)) { choisi = i; }
            gauche = z.droite() + 4;
        }
        return choisi;
    }

    // Des pastilles de couleur, sur autant de lignes qu'il faut. Donne le rang de celle qui est choisie, ou -1.
    method(int) pastilles(x: double, y: double, largeur: double, noms: string[], couleurs: Color[], actuelle: int) {
        var choisie = actuelle;
        placePastilles(x, y, largeur, noms, (i, z) => {
            let estChoisie = i == actuelle;
            w.roundRect(z.x, z.y, z.largeur, z.hauteur, 15, if (estChoisie) couleurs[i] else trait());
            if (!estChoisie) { w.roundRect(z.x + 1, z.y + 1, z.largeur - 2, z.hauteur - 2, 14, if (survole(z)) papier() else Color.White); }
            w.circle(z.x + 15, z.y + 15, 5, if (estChoisie) Color.White else couleurs[i]);
            w.text(z.x + 26, z.y + (z.hauteur - w.textHeight(15)) / 2, noms[i], 15, if (estChoisie) Color.White else encre());
            if (clique(z)) { choisie = i; }
        });
        return choisie;
    }

    // La hauteur qu'occuperont ces pastilles.
    method(double) hauteurPastilles(largeur: double, noms: string[]) {
        var bas = 0.0;
        placePastilles(0, 0, largeur, noms, (i, z) => { bas = z.bas(); });
        return bas;
    }

    private method placePastilles(x: double, y: double, largeur: double, noms: string[], pose: (int, Zone) => void) {
        var z = zone(x, y, 0, 30);
        for (let i, nom in noms) {
            z.largeur = w.textWidth(nom, 15) + 40;
            if (z.x > x && z.droite() > x + largeur) { z.x = x; z.y += 38; }
            pose(i, z);
            z.x = z.droite() + 8;
        }
    }

    // Une case à cocher ; donne son nouvel état.
    method(bool) caseACocher(x: double, y: double, texte: string, estCochee: bool) {
        let z = zone(x, y, 30 + w.textWidth(texte, TAILLE), 22);
        w.roundRect(x, y, 22, 22, 5, if (estCochee) accent() else if (survole(z)) encrePale() else trait());
        if (!estCochee) { w.roundRect(x + 2, y + 2, 18, 18, 4, Color.White); }
        else { w.line(x + 6, y + 11, x + 10, y + 15.5, 2.5, Color.White); w.line(x + 10, y + 15.5, x + 16.5, y + 7, 2.5, Color.White); }
        w.text(x + 30, y + (22 - w.textHeight(TAILLE)) / 2, texte, TAILLE, encre());
        return if (clique(z)) !estCochee else estCochee;
    }

    // Un champ de texte, qui dit en gris ce qu'il attend tant qu'il est vide ; donne son nouveau contenu.
    method(string) champ(x: double, y: double, largeur: double, contenu: string, invite: string) {
        var nouveau = contenu;
        if (estActive) { nouveau = w.field(x, y, largeur, contenu); }
        else {
            w.roundRect(x, y, largeur, 36, 4, trait());
            w.roundRect(x + 1, y + 1, largeur - 2, 34, 3, Color.White);
            w.ecrisDans(zone(x, y, largeur - 8, 36), x + 10, contenu, 18, encre());
        }
        if (nouveau == "") { w.ecrisDans(zone(x, y, largeur - 8, 36), x + 12, invite, TAILLE, rgb(165, 171, 184)); }
        return nouveau;
    }

    // Une barre qui se remplit : `part` va de 0 à 1.
    method jauge(z: Zone, part: double) {
        let rayon = z.hauteur / 2;
        w.roundRect(z.x, z.y, z.largeur, z.hauteur, rayon, trait());
        let pleine = z.largeur * max(0, min(part, 1));
        if (pleine > 0) { w.roundRect(z.x, z.y, max(pleine, z.hauteur), z.hauteur, rayon, accent()); }
    }

    // Une ligne d'explication en bas de la fenêtre.
    method note(texte: string) {
        let montre = w.coupe(texte, TAILLE, w.width - 80);
        let largeur = w.textWidth(montre, TAILLE) + 40;
        let z = zone((w.width - largeur) / 2, w.height - 56, largeur, 38);
        w.roundRect(z.x, z.y, z.largeur, z.hauteur, 19, encre());
        w.ecrisAuCentre(z, montre, TAILLE, Color.White);
    }
}

// --- Listes ---

// Une liste aussi longue que l'on veut, que l'on parcourt à la molette, à la souris ou au clavier. Avec plusieurs colonnes, c'est une grille.
class Liste {
    var choisi: int = -1;                   // le rang de la ligne choisie, ou -1
    var colonnes: int = 1;
    let estAuClavier: bool = true;          // les flèches la parcourent ; faux si une autre liste s'en sert déjà
    private var defile: double = 0;         // la hauteur cachée au-dessus
    private var fond: Canvas? = null;       // les lignes s'y dessinent : ce qui dépasse n'en sort pas
    private var prise: double? = null;      // là où la barre de défilement est tenue
    private var dernierClic: double = -1;

    // Dessine ces lignes, ou ces cases. `ligne` reçoit le dessin où écrire, le rang de la ligne et sa place. Vrai après un double clic ou
    // Entrée.
    method(bool) dessine(page: Page, z: Zone, nombre: int, hauteur: double, ligne: (Canvas, int, Zone) => void) {
        let w = page.w;
        let total = (nombre + colonnes - 1) / colonnes * hauteur;
        let reste = max(0, total - z.hauteur);          // ce qui ne tient pas
        choisi = min(choisi, nombre - 1);

        var estOuverte = false;
        if (page.survole(z)) { defile -= w.wheel * hauteur * 2; }
        estOuverte = clavier(page, z, nombre, hauteur) || estOuverte;
        glisse(page, z, total, reste);
        defile = max(0, min(defile, reste));

        let surBarre = reste > 0 && w.mouseX >= z.droite() - 14;
        let largeur = (z.largeur - (if (reste > 0) 14 else 0)) / colonnes;
        let colonne = min(floor((w.mouseX - z.x) / largeur), colonnes - 1);
        let sous = if (page.survole(z) && !surBarre && prise == null) floor((w.mouseY - z.y + defile) / hauteur) * colonnes + colonne else -1;
        if (sous >= 0 && sous < nombre && page.clique(z)) {
            let maintenant = clock();
            if (sous == choisi && maintenant - dernierClic < 0.4) { estOuverte = true; }
            choisi = sous;
            dernierClic = maintenant;
        }

        let c = surface(ceil(z.largeur), ceil(z.hauteur));
        c.font = w.font;
        c.clear(Color.White);
        let premiere = floor(defile / hauteur) * colonnes;
        for (let i in premiere..<min(nombre, premiere + (ceil(z.hauteur / hauteur) + 1) * colonnes)) {
            let place = zone(i % colonnes * largeur, i / colonnes * hauteur - defile, largeur, hauteur);
            if (i == choisi) { c.rect(place.x, place.y, place.largeur, place.hauteur, accentPale()); }
            else if (i == sous) { c.rect(place.x, place.y, place.largeur, place.hauteur, papier()); }
            ligne(c, i, place);
        }
        if (reste > 0) {
            let barre = barreDe(z, total, reste);
            c.roundRect(z.largeur - 10, barre.y - z.y, 6, barre.hauteur, 3, if (prise != null) encrePale() else rgb(200, 205, 215));
        }
        w.image(c, z.x, z.y);
        return estOuverte;
    }

    // Choisit une ligne, et la montre.
    method choisis(rang: int, hauteur: double, visible: double) {
        choisi = rang;
        let rangee = rang / colonnes;
        defile = max(min(defile, rangee * hauteur), (rangee + 1) * hauteur - visible);
    }

    // Revient au début, sans rien choisir.
    method remonte() { choisi = -1; defile = 0; }

    private method(bool) clavier(page: Page, z: Zone, nombre: int, hauteur: double) {
        if (nombre == 0 || !estAuClavier) { return false; }
        let parPage = max(1, floor(z.hauteur / hauteur) - 1) * colonnes;
        var voulu = choisi;
        if (page.touche(Key.Down)) { voulu = if (choisi < 0) 0 else if (choisi / colonnes < (nombre - 1) / colonnes) choisi + colonnes else choisi; }
        if (page.touche(Key.Up)) { voulu = if (choisi < 0) nombre - 1 else if (choisi >= colonnes) choisi - colonnes else choisi; }
        if (colonnes > 1 && page.touche(Key.Right)) { voulu = choisi + 1; }
        if (colonnes > 1 && page.touche(Key.Left)) { voulu = if (choisi < 0) nombre - 1 else choisi - 1; }
        if (page.touche(Key.PageDown)) { voulu += parPage; }
        if (page.touche(Key.PageUp)) { voulu -= parPage; }
        if (page.touche(Key.Home)) { voulu = 0; }
        if (page.touche(Key.End)) { voulu = nombre - 1; }
        if (voulu != choisi) { choisis(max(0, min(voulu, nombre - 1)), hauteur, z.hauteur); }
        return choisi >= 0 && page.touche(Key.Enter);
    }

    private method glisse(page: Page, z: Zone, total: double, reste: double) {
        let w = page.w;
        if (reste <= 0 || !w.isMouseDown() || !page.estActive) { prise = null; return; }
        let barre = barreDe(z, total, reste);
        if (w.wasClicked() && z.contient(w.mouseX, w.mouseY) && w.mouseX >= z.droite() - 14) {
            // Un clic à côté de la barre l'amène sous la souris.
            prise = if (w.mouseY >= barre.y && w.mouseY < barre.bas()) w.mouseY - barre.y else barre.hauteur / 2;
        }
        if (let tenue = prise) { defile = (w.mouseY - tenue - z.y) / max(1, z.hauteur - barre.hauteur) * reste; }
    }

    private method(Zone) barreDe(z: Zone, total: double, reste: double) {
        let longueur = max(30, z.hauteur * z.hauteur / total);
        return zone(z.droite() - 10, z.y + (z.hauteur - longueur) * max(0, min(defile, reste)) / reste, 6, longueur);
    }

    private method(Canvas) surface(largeur: int, hauteur: int) {
        if (let deja = fond && deja.width == largeur && deja.height == hauteur) { return deja; }
        let neuf = Canvas(largeur, hauteur);
        fond = neuf;
        return neuf;
    }
}

test "une zone contient ses bords du haut et de gauche seulement" {
    let z = zone(10, 20, 30, 40);
    check(z.contient(10, 20) && z.contient(39.9, 59.9));
    check(!z.contient(40, 30) && !z.contient(20, 60) && !z.contient(9, 30));
    check(z.reduite(5) == zone(15, 25, 20, 30));
}

test "un texte trop long est coupé" {
    let c = Canvas(10, 10);
    check(c.coupe("court", 16, 200) == "court");
    let coupé = c.coupe("un texte vraiment beaucoup trop long", 16, 120);
    check(coupé.endsWith("…") && c.textWidth(coupé, 16) <= 120 && coupé.length > 5);
    check(c.coupe("long", 16, 1) == "");
}
