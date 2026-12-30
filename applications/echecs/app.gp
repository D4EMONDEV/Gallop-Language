// La fenêtre du jeu : l'échiquier à gauche, la partie à droite.
import cerveau;
import documents;
import elements;
import fichier;
import notation;
import nouvelle;
import ouvertures;
import partie;
import pieces;
import position;

let LARGEUR = 1024.0;
let HAUTEUR = 720.0;
private let BORD = 40.0;                        // autour de l'échiquier, où s'écrivent les lettres et les nombres
private let CASE = 80.0;
private let PANNEAU = 728.0;
private let LARGE = 280.0;                      // du panneau
private let LIGNE = 30.0;                       // d'un coup dans la liste
private let TRAJET = 0.18;                      // secondes, pour une pièce qui glisse d'une case à l'autre

private struct Glissade { piece: int; de: int; vers: int; debut: double; }

// Ce que l'ordinateur est en train de chercher.
private struct Recherche { tache: Task<Avis>; nouvelles: Channel<Avis>; debut: double; estUnConseil: bool; }

class App {
    let page: Page;
    let fichier: Document<PartieGardee>;
    var partie: Partie;
    var ordinateur: int? = NOIRS;               // le camp qu'il joue, ou null si l'on est deux
    var niveau: int = 2;
    var enBas: int = BLANCS;
    var vue: int? = null;                       // le nombre de coups montrés, si ce n'est pas tous
    var choisie: int = -1;                      // la case dont on veut jouer la pièce
    var promotion: int[] = [];                  // les coups entre lesquels il faut choisir : un pion est arrivé au bout
    var nouvelle: Nouvelle? = null;             // la boîte « Nouvelle partie », quand elle est ouverte
    var conseil: int = 0;
    var avis: Avis = Avis { };                  // le dernier de l'ordinateur
    let son: Sound?;
    private var montree: Position;              // la position dessinée
    private var permis: int[];
    private var recherche: Recherche? = null;
    private var estTenue: bool = false;         // la pièce choisie suit la souris
    private var etaitChoisie: bool = false;     // elle l'était avant ce clic : un second la lâche
    private var glissades: Glissade[] = [];
    private var message: string = "";
    private var finDuMessage: double = 0;
    private let images: Canvas?[] = lesImages();
    private let niveaux: Niveau[] = lesNiveaux();
    private let connues: Ouverture[] = lesOuvertures();
    private let liste: ScrollList = ScrollList { columns: 2, usesKeys: false };

    constructor(page: Page, fichier: Document<PartieGardee>, son: Sound?) {
        this.page = page;
        this.fichier = fichier;
        this.son = son;
        partie = Partie(POSITION_DE_DEPART);
        montree = partie.positionApres(0);
        permis = montree.coupsPermis();
    }

    method dis(texte: string) { message = texte; finDuMessage = clock() + 4; }

    // --- Partie ---

    method ouvre(g: PartieGardee) {
        arreteLaRecherche();
        partie = rejoue(g);
        ordinateur = campNomme(g.ordinateur);
        niveau = max(0, min(g.niveau, niveaux.length - 1));
        enBas = campNomme(g.enBas) ?? BLANCS;
        vue = null;
        change();
    }

    method(PartieGardee) aGarder() {
        return PartieGardee {
            depart: partie.depart, coups: partie.coups.map(c => enCases(c)), abandon: if (let a = partie.abandon) nomDuCamp(a) else null,
            ordinateur: if (let o = ordinateur) nomDuCamp(o) else null, niveau: niveau, enBas: nomDuCamp(enBas)
        };
    }
    private method garde() { if (!fichier.save(aGarder())) { dis("Impossible d'écrire ${fichier.path ?? ""}"); } }

    // Après tout changement de ce que montre l'échiquier.
    private method change() {
        montree = partie.positionApres(vue ?? partie.coups.length);
        permis = if (vue == null && partie.fin() == null) montree.coupsPermis() else [];
        choisie = -1;
        estTenue = false;
        promotion = [];
        conseil = 0;
        glissades.clear();
        message = "";
        liste.select((vue ?? partie.coups.length) - 1 + decalage(), LIGNE, 9 * LIGNE);
    }

    // La première ligne de la liste a une case vide si les Noirs ont commencé.
    private method(int) decalage() { return if (partie.coups.length > 0 && !partie.estAuxBlancs(0)) 1 else 0; }

    method joue(c: int, glisse: bool) {
        arreteLaRecherche();
        let piece = partie.position.cases[depart(c)];
        partie.joue(c);
        change();
        if (glisse) {
            glissades.push(Glissade { piece: piece, de: depart(c), vers: arrivee(c), debut: clock() });
        }
        if (genre(c) == ROQUE) {
            let versLaDroite = arrivee(c) > depart(c);
            glissades.push(Glissade { piece: TOUR | camp(piece) << 3, de: if (versLaDroite) depart(c) + 3 else depart(c) - 4, vers: if (versLaDroite) depart(c) + 1 else depart(c) - 1, debut: clock() });
        }
        son?.play();
        garde();
    }

    // Reprend le dernier coup, et avant lui celui de l'ordinateur, pour que ce soit de nouveau à soi de jouer.
    method reprends() {
        if (partie.coups.length == 0) { return; }
        arreteLaRecherche();
        if (partie.abandon != null) { partie.abandon = null; }
        else {
            partie.reprends();
            if (partie.position.trait == (ordinateur ?? -1) && partie.coups.length > 0) { partie.reprends(); }
        }
        vue = null;
        change();
        garde();
    }

    method commence(n: Nouvelle) {
        arreteLaRecherche();
        partie = Partie(POSITION_DE_DEPART);
        niveau = n.niveau;
        ordinateur = n.campDeLOrdinateur();
        enBas = if (let o = ordinateur) autre(o) else BLANCS;
        vue = null;
        avis = Avis { };
        change();
        garde();
    }

    method montre(nombre: int) {
        let bon = max(0, min(nombre, partie.coups.length));
        if (bon == (vue ?? partie.coups.length)) { return; }
        vue = if (bon == partie.coups.length) null else bon;
        change();
    }

    // --- L'ordinateur ---

    method(bool) reflechitIl() { return recherche != null; }
    private method(bool) aLuiDeJouer() { return partie.position.trait == (ordinateur ?? -1) && partie.fin() == null; }

    private method cherche(reglage: Reglage, estUnConseil: bool) {
        let nouvelles = Channel<Avis>();
        let p = partie.position;
        avis = Avis { };
        recherche = Recherche { tache: start(() => reflechis(p, reglage, nouvelles)), nouvelles: nouvelles, debut: clock(), estUnConseil: estUnConseil };
    }

    method arreteLaRecherche() {
        recherche?.tache?.cancel();
        recherche = null;
    }

    method demandeUnConseil() {
        if (recherche != null || aLuiDeJouer() || partie.fin() != null) { return; }
        vue = null;
        change();
        cherche(niveaux.last().reglage with { secondes: 2.0 }, true);
    }

    // À chaque image : l'ordinateur commence, continue ou a fini.
    private method faisJouerLOrdinateur() {
        let r = recherche ?? {
            if (aLuiDeJouer() && nouvelle == null) {
                let habituel = if (niveaux[niveau].ouvertures && partie.depart == POSITION_DE_DEPART) coupHabituel(connues, partie.noms) else null;
                let connu = if (habituel == null) null else lisLeCoup(partie.position, habituel, FRANCAIS);
                if (connu == null) { cherche(niveaux[niveau].reglage, false); }
                else { let c = connu; recherche = Recherche { tache: start(() => Avis { coup: c }), nouvelles: Channel<Avis>(), debut: clock(), estUnConseil: false }; }
            }
            return;
        };
        while (let a = r.nouvelles.receive(0)) { avis = a; }
        // Une réponse qui tombe d'un coup se verrait à peine.
        if (!r.tache.isDone() || !r.estUnConseil && clock() - r.debut < 0.45) { return; }
        let fini = r.tache.wait();
        recherche = null;
        if (fini.coup == 0) { return; }
        if (fini.profondeur > 0) { avis = fini; }
        if (r.estUnConseil) { conseil = fini.coup; dis("Conseil : ${ecrisLeCoup(partie.position, fini.coup, FRANCAIS)}"); return; }
        vue = null;
        joue(fini.coup, true);
    }

    // --- Image ---

    // Quelque chose bouge tout seul : l'image suivante ne peut pas attendre un geste.
    method(double) attente() { return if (glissades.length > 0) 0.0 else if (recherche != null) 0.05 else 0.4; }

    method dessine() {
        faisJouerLOrdinateur();
        page.begin();
        page.isActive = nouvelle == null;
        touches();
        echiquier();
        panneau();
        page.isActive = true;
        if (let n = nouvelle) {
            match (n.dessine(page, niveaux)) {
                Commencer => { nouvelle = null; commence(n); }
                Annuler => { nouvelle = null; }
                Attendre => {}
            }
        }
    }

    private method touches() {
        let w = page.window;
        let montres = vue ?? partie.coups.length;
        if (page.wasTyped(Key.Left)) { montre(montres - 1); }
        if (page.wasTyped(Key.Right)) { montre(montres + 1); }
        if (page.wasTyped(Key.Home)) { montre(0); }
        if (page.wasTyped(Key.End)) { montre(partie.coups.length); }
        if (page.wasTyped(Key.Z) && w.isDown(Key.Control) || page.wasTyped(Key.Backspace)) { reprends(); }
        if (page.wasTyped(Key.F)) { enBas = autre(enBas); garde(); }
        if (page.wasTyped(Key.C)) { demandeUnConseil(); }
        if (page.wasTyped(Key.N)) { proposeUneNouvelle(); }
        if (page.wasTyped(Key.Escape)) { choisie = -1; promotion = []; conseil = 0; }
    }

    method proposeUneNouvelle() { nouvelle = Nouvelle { niveau: niveau, adversaire: if (ordinateur == null) 1 else 0, couleur: if ((ordinateur ?? NOIRS) == NOIRS) 0 else 1 }; }

    // --- L'échiquier ---

    method(Area) zone(place: int) {
        let x = if (enBas == BLANCS) colonne(place) else 7 - colonne(place);
        let y = if (enBas == BLANCS) 7 - rangee(place) else rangee(place);
        return area(BORD + x * CASE, BORD + y * CASE, CASE, CASE);
    }
    private method(int) caseSousLaSouris() {
        let w = page.window;
        let x = floor((w.mouseX - BORD) / CASE);
        let y = floor((w.mouseY - BORD) / CASE);
        if (x < 0 || x > 7 || y < 0 || y > 7) { return -1; }
        return if (enBas == BLANCS) placeEn(x, 7 - y) else placeEn(7 - x, y);
    }

    private method echiquier() {
        let w = page.window;
        if (promotion.length > 0) { decor(); choisisLaPromotion(); return; }
        if (page.isActive) { gestes(); }
        decor();
        if (choisie >= 0) {
            for (let c in permis) {
                if (depart(c) != choisie) { continue; }
                let z = zone(arrivee(c));
                if (montree.cases[arrivee(c)] != 0) { w.circle(z.x + CASE / 2, z.y + CASE / 2, 38, 6, rgb(40, 70, 40, 90)); }
                else { w.circle(z.x + CASE / 2, z.y + CASE / 2, 12, rgb(40, 70, 40, 90)); }
            }
        }
        if (conseil != 0) { fleche(depart(conseil), arrivee(conseil)); }
        if (estTenue && choisie >= 0) { pose(montree.cases[choisie], w.mouseX - CASE / 2, w.mouseY - CASE / 2 - 6); }
    }

    private method gestes() {
        let w = page.window;
        let la = caseSousLaSouris();
        if (w.wasClicked() && la >= 0) {
            if (choisie >= 0 && tente(choisie, la, true)) { return; }
            etaitChoisie = la == choisie;
            choisie = if (permis.any(c => depart(c) == la)) la else -1;
            estTenue = choisie >= 0;
            conseil = 0;
            if (vue != null) { dis("Pour jouer, revenez au dernier coup : touche Fin"); }
        }
        if (estTenue && !w.isMouseDown()) {
            estTenue = false;
            if (la == choisie) { if (etaitChoisie) { choisie = -1; } }
            else if (la < 0 || !tente(choisie, la, false)) { choisie = -1; }
        }
    }

    // Joue ce coup s'il est permis, et si c'est à nous.
    private method(bool) tente(de: int, vers: int, glisse: bool) {
        if (montree.trait == (ordinateur ?? -1)) { return false; }
        let possibles = permis.filter(c => depart(c) == de && arrivee(c) == vers);
        if (possibles.length == 0) { return false; }
        if (possibles.length > 1) { promotion = possibles; choisie = -1; estTenue = false; }
        else { joue(possibles[0], glisse); }
        return true;
    }

    private method choisisLaPromotion() {
        let w = page.window;
        let z = zone(arrivee(promotion[0]));
        let versLeBas = z.y < HAUTEUR / 2;
        w.rect(BORD, BORD, 8 * CASE, 8 * CASE, rgb(20, 20, 20, 120));
        for (let i, c in promotion) {
            let la = area(z.x, if (versLeBas) z.y + i * CASE else z.y - i * CASE, CASE, CASE);
            w.rect(la.x, la.y, CASE, CASE, if (page.isOver(la)) rgb(255, 236, 170) else rgb(250, 246, 236));
            pose(position.promotion(c) | montree.trait << 3, la.x, la.y);
            if (page.wasClicked(la)) { joue(c, false); return; }
        }
        if (page.window.wasClicked() && !area(z.x, if (versLeBas) z.y else z.y - 3 * CASE, CASE, 4 * CASE).contains(w.mouseX, w.mouseY)) { promotion = []; }
    }

    private method decor() {
        let w = page.window;
        w.roundRect(BORD - 32, BORD - 32, 8 * CASE + 64, 8 * CASE + 64, 10, rgb(94, 68, 50));
        let montres = vue ?? partie.coups.length;
        let dernier = if (montres > 0) partie.coups[montres - 1] else 0;
        let enEchec = if (montree.estEnEchec()) montree.roi(montree.trait) else -1;
        for (let place in 0..119) {
            if (place & 0x88 != 0) { continue; }
            let z = zone(place);
            w.rect(z.x, z.y, CASE, CASE, if (estClaire(place)) rgb(238, 220, 190) else rgb(178, 142, 108));
            if (dernier != 0 && (place == depart(dernier) || place == arrivee(dernier))) { w.rect(z.x, z.y, CASE, CASE, rgb(236, 200, 60, 110)); }
            if (place == choisie) { w.rect(z.x, z.y, CASE, CASE, rgb(110, 160, 90, 150)); }
            if (place == enEchec) { w.rect(z.x, z.y, CASE, CASE, rgb(220, 60, 50, 150)); }
        }
        for (let i in 0..7) {
            let lettre = "${char(int('a') + (if (enBas == BLANCS) i else 7 - i))}";
            let nombre = "${if (enBas == BLANCS) 8 - i else i + 1}";
            w.textCenter(area(BORD + i * CASE, BORD + 8 * CASE, CASE, 32), lettre, 15, rgb(232, 214, 190));
            w.textCenter(area(BORD - 32, BORD + i * CASE, 32, CASE), nombre, 15, rgb(232, 214, 190));
        }
        glissades = glissades.filter(g => clock() - g.debut < TRAJET);
        for (let place in 0..119) {
            if (place & 0x88 != 0 || montree.cases[place] == 0 || estTenue && place == choisie || glissades.any(g => g.vers == place)) { continue; }
            let z = zone(place);
            pose(montree.cases[place], z.x, z.y);
        }
        for (let g in glissades) {
            let part = min((clock() - g.debut) / TRAJET, 1.0);
            let doux = part * part * (3.0 - 2.0 * part);
            let a = zone(g.de);
            let b = zone(g.vers);
            pose(g.piece, a.x + (b.x - a.x) * doux, a.y + (b.y - a.y) * doux);
        }
    }

    private method pose(piece: int, x: double, y: double) { page.window.image(images[piece]!, x + 1, y + 1, CASE - 2, CASE - 2); }

    private method fleche(de: int, vers: int) {
        let a = zone(de);
        let b = zone(vers);
        let x = b.x - a.x;
        let y = b.y - a.y;
        let long = sqrt(x * x + y * y);
        let ux = x / long;
        let uy = y / long;
        let point = (avant: double, cote: double) => [a.x + CASE / 2 + ux * avant - uy * cote, a.y + CASE / 2 + uy * avant + ux * cote];
        page.window.polygon([point(18, -7), point(long - 26, -7), point(long - 26, -19), point(long + 4, 0), point(long - 26, 19), point(long - 26, 7), point(18, 7)].flatten(), rgb(40, 104, 214, 190));
    }

    // --- Le panneau ---

    private method panneau() {
        let w = page.window;
        joueur(autre(enBas), 16);
        joueur(enBas, 652);

        let ouverture = nomDeLOuverture(connues, partie.noms) ?? "";
        w.text(PANNEAU, 76, w.fitText(if (partie.depart == POSITION_DE_DEPART) ouverture else "Position choisie", 15, LARGE), 15, paleInk());
        let cadre = area(PANNEAU, 102, LARGE, 9 * LIGNE + 20);
        page.card(cadre);
        let nombre = partie.coups.length + decalage();
        let avant = liste.selected;
        liste.draw(page, cadre.shrunk(10), nombre, LIGNE, (c, i, z) => {
            let rang = i - decalage();
            if (rang < 0) { return; }
            if (partie.estAuxBlancs(rang)) { c.textRight(z.x + 34, z.y + 6, "${partie.numero(rang)}.", 14, paleInk()); }
            c.textIn(z, z.x + 42, partie.noms[rang], 16, if (rang < (vue ?? partie.coups.length)) ink() else paleInk());
        });
        if (nombre == 0) { w.textCenter(cadre, "Les Blancs commencent", 15, paleInk()); }
        if (liste.selected != avant && page.isActive) { montre(liste.selected - decalage() + 1); }

        etat(area(PANNEAU, 400, LARGE, 60));
        boutons();
    }

    private method joueur(c: int, y: double) {
        let w = page.window;
        let nom = if (c == (ordinateur ?? -1)) "Ordinateur · ${niveaux[niveau].nom}" else if (ordinateur == null) (if (c == BLANCS) "Blancs" else "Noirs") else "Vous";
        let aLui = montree.trait == c && partie.fin() == null;
        w.circle(PANNEAU + 9, y + 11, 9, ink());
        w.circle(PANNEAU + 9, y + 11, 7.5, if (c == BLANCS) Color.White else rgb(66, 60, 58));
        w.text(PANNEAU + 28, y, nom, 18, if (aLui) accent() else ink());
        if (partie.depart != POSITION_DE_DEPART) { return; }
        // Ce qu'il a pris, de la plus petite à la plus grande.
        var x = PANNEAU + 24;
        let prises = pieces(autre(c));
        for (let s in PION..DAME) {
            for (let _ in 0..<prises[s]) { w.image(images[s | autre(c) << 3]!, x, y + 22, 24, 24); x += if (s == PION) 9 else 13; }
            if (prises[s] > 0) { x += 7; }
        }
        let avance = valeurDe(prises) - valeurDe(pieces(c));
        if (avance > 0) { w.text(x + 8, y + 26, "+${avance}", 14, paleInk()); }
    }

    // Combien il manque de pièces de chaque sorte à ce camp, par rapport au départ. Un pion promu ne compte pas comme une prise.
    private method(int[]) pieces(c: int) {
        let manque = [0, 8, 2, 2, 2, 1, 0].copy();
        for (let i in 0..<montree.combien[c]) { manque[sorte(montree.cases[montree.listes[c << 4 | i]])]--; }
        for (let s in CAVALIER..DAME) { if (manque[s] < 0) { manque[PION] += manque[s]; manque[s] = 0; } }
        manque[PION] = max(0, manque[PION]);
        return manque;
    }
    private method(int) valeurDe(prises: int[]) { return prises[PION] + 3 * prises[CAVALIER] + 3 * prises[FOU] + 5 * prises[TOUR] + 9 * prises[DAME]; }

    private method etat(z: Area) {
        let w = page.window;
        var titre = "";
        var suite = "";
        let fin = partie.fin();
        if (fin != null) {
            titre = pourquoi(fin);
            suite = match (gagnant(fin)) {
                null => if (titre == "Pat") "Partie nulle : aucun coup possible" else "Partie nulle";
                BLANCS => vainqueur(BLANCS);
                else => vainqueur(NOIRS);
            };
            w.roundRect(z.x, z.y, z.width, z.height, 10, paleAccent());
        } else if (let r = recherche) {
            titre = if (r.estUnConseil) "Il cherche un conseil…" else "L'ordinateur réfléchit…";
            if (avis.profondeur > 1 && niveau >= 4) { suite = "${avis.profondeur} coups d'avance, ${enMilliers(avis.noeuds)} positions"; }
        } else {
            titre = if (ordinateur == null) "Aux ${if (partie.position.trait == BLANCS) "Blancs" else "Noirs"} de jouer" else "À vous de jouer";
            if (partie.position.estEnEchec()) { titre = "Échec ! ${titre}"; }
            if (let v = vue) { titre = "Coup ${v} sur ${partie.coups.length}"; suite = "→ pour avancer, Fin pour revenir"; }
        }
        if (message != "" && clock() < finDuMessage) { suite = message; }
        w.text(z.x + 12, z.y + 11, w.fitText(titre, 18, z.width - 20), 18, ink());
        w.text(z.x + 12, z.y + 39, w.fitText(suite, 14, z.width - 20), 14, paleInk());
    }

    private method(string) vainqueur(c: int) {
        if (let o = ordinateur) { return if (c == o) "L'ordinateur gagne" else "Bravo, vous gagnez !"; }
        return if (c == BLANCS) "Les Blancs gagnent" else "Les Noirs gagnent";
    }

    private method boutons() {
        let moitie = (LARGE - 8) / 2;
        let bouton = (x: double, y: double, large: double, texte: string) => page.button(area(PANNEAU + x, y, large, 36), texte, Style.Plain);
        if (bouton(0, 468, moitie, "Reprendre")) { reprends(); }
        if (bouton(moitie + 8, 468, moitie, "Un conseil")) { demandeUnConseil(); }
        if (bouton(0, 510, moitie, "Retourner")) { enBas = autre(enBas); garde(); }
        if (bouton(moitie + 8, 510, moitie, "Abandonner") && partie.fin() == null) {
            arreteLaRecherche();
            partie.abandon = if (let o = ordinateur) autre(o) else partie.position.trait;
            vue = null;
            change();
            garde();
        }
        if (bouton(0, 552, moitie, "Ouvrir…")) { demandeUnFichier(); }
        if (bouton(moitie + 8, 552, moitie, "Enregistrer…")) { enregistre(); }
        if (page.button(area(PANNEAU, 594, LARGE, 36), "Nouvelle partie", Style.Strong)) { proposeUneNouvelle(); }
    }

    // --- Fichiers .pgn ---

    private method demandeUnFichier() {
        try { if (let chemin = page.window.chooseFile(["pgn"])) { ouvreLePgn(chemin); } }
        catch (e: MediaError) { dis(e.message); }
    }

    // À deux, pour que l'ordinateur ne s'en mêle pas.
    method ouvreLePgn(chemin: string) {
        let texte = readFile(chemin) ?? { dis("Impossible de lire ${chemin}"); return; };
        try {
            let lue = lisLePgn(texte);
            arreteLaRecherche();
            partie = lue;
            ordinateur = null;
            vue = if (lue.coups.length > 0) 0 else null;
            change();
            garde();
            dis("${lue.coups.length} demi-coups : ← et → pour les revoir");
        } catch (e: PartieIllisible) { dis(e.message); }
    }

    private method enregistre() {
        try {
            let chemin = page.window.chooseNewFile("partie.pgn") ?? return;
            enregistreEn(chemin);
        } catch (e: MediaError) { dis(e.message); }
    }
    method enregistreEn(chemin: string) {
        let nom = (c: int) => if (c == (ordinateur ?? -1)) "Mes échecs, niveau ${niveaux[niveau].nom}" else "?";
        dis(if (writeFile(chemin, ecrisLePgn(partie, nom(BLANCS), nom(NOIRS), now()))) "Enregistrée" else "Impossible d'écrire ${chemin}");
    }
}

private method(string) enMilliers(n: int) {
    if (n < 1000) { return "${n}"; }
    return if (n < 1_000_000) "${n / 1000} 000" else "${n / 1_000_000} ${"${n / 1000 % 1000}".alignRight(3).replace(" ", "0")} 000";
}
