// Dessiner le plan à la souris : chaque outil, ce que l'on a choisi, et ce que l'on est en train de tirer.
import catalogue;
import dessin;
import dossier;
import elements;
import modele;
import murs;
import plan;
import pose;

enum Outil { Choisir, Piece, Mur, Porte, Fenetre, Meuble }

enum Choix {
    Rien,
    UnMur(rang: int),
    UneOuverture(mur: int, rang: int),
    UnMeuble(rang: int),
    UneSalle(la: Endroit)
}

// Ce que la souris tient.
private enum Prise {
    Rien,
    Feuille(x: int, y: int),                    // où elle était
    Coin(la: Endroit),
    LeMur(rang: int, depuis: Vecteur),
    LOuverture(o: Ouverture),
    LeMeuble(rang: int, ecart: Vecteur),
    Rectangle(depuis: Endroit)
}

class Atelier {
    let dossier: Dossier;
    let vue: Vue;
    var outil: Outil = Outil.Choisir;
    var choix: Choix = Choix.Rien;
    var ouverture: Ouverture = Ouverture { genre: Genre.Porte, place: 0, largeur: 83 };      // la prochaine à poser
    var enMain: Meuble? = null;                 // le prochain meuble
    private var prise: Prise = Prise.Rien;
    private var avant: string = "";             // la maison au début du geste
    private var aBouge: bool = false;
    private var pressX: int = 0;
    private var pressY: int = 0;
    private var debut: Endroit? = null;         // le mur que l'on trace part de là
    private var saisie: string = "";            // sa longueur, tapée au clavier
    private var refus: string = "";             // pourquoi un clic ne poserait rien

    method prends(o: Outil) {
        outil = o;
        debut = null;
        saisie = "";
        if (!(o is Meuble)) { enMain = null; }
        if (!(o is Choisir)) { choix = Choix.Rien; }
        if (o is Porte) { ouverture = Ouverture { genre: Genre.Porte, place: 0, largeur: 83 }; }
        if (o is Fenetre) { ouverture = Ouverture { genre: Genre.Fenetre, place: 0, largeur: 120 }; }
    }

    method oublie() { choix = Choix.Rien; prise = Prise.Rien; debut = null; saisie = ""; }

    // La salle choisie, si elle est encore là.
    method(Salle?) salle() { return if (choix is UneSalle(la)) dossier.plan.salleEn(exact(la)) else null; }

    private method(double) presDe() { return 11 / vue.echelle; }         // onze pixels, en centimètres

    // Ce que l'on fait de la souris et du clavier.
    method agis(page: Page) {
        let w = page.window;
        let estDessus = page.isOver(vue.zone);
        if (estDessus && w.wheel != 0) { vue.zoome(w.wheel, w.mouseX, w.mouseY); }
        let ici = vue.surPlan(w.mouseX, w.mouseY);
        if (!(prise is Rien)) { tire(w, ici); return; }
        if (page.isActive) { clavier(page, ici); }
        if (!estDessus) { return; }
        if (w.wasClicked(MouseButton.Middle)) { saisis(w, Prise.Feuille(w.mouseX, w.mouseY)); return; }
        if (w.wasClicked(MouseButton.Right)) {
            if (debut != null || enMain != null) { debut = null; saisie = ""; enMain = null; } else { saisis(w, Prise.Feuille(w.mouseX, w.mouseY)); }
            return;
        }
        if (!w.wasClicked()) { return; }
        match (outil) {
            Choisir => choisis(w, ici);
            Piece => saisis(w, Prise.Rectangle(aimante(dossier.plan, ici, null, false, presDe(), [])));
            Mur => traceLeMur(w, ici);
            Porte, Fenetre => perce(ici);
            Meuble => depose(ici);
        }
    }

    private method saisis(w: Window, p: Prise) {
        prise = p;
        avant = toJson(dossier.maison);
        aBouge = false;
        pressX = w.mouseX;
        pressY = w.mouseY;
    }

    // --- Choisir ---

    private method choisis(w: Window, ici: Vecteur) {
        // Un coin du mur déjà choisi, d'abord.
        if (choix is UnMur(rang) && rang < dossier.maison.murs.length) {
            for (let e in [dossier.maison.murs[rang].a, dossier.maison.murs[rang].b]) {
                if (exact(e).moins(ici).taille() < presDe()) { saisis(w, Prise.Coin(e)); return; }
            }
        }
        choix = sous(ici);
        match (choix) {
            Rien, UneSalle => saisis(w, Prise.Feuille(w.mouseX, w.mouseY));
            UnMur(rang) => saisis(w, Prise.LeMur(rang, ici));
            UneOuverture(mur, rang) => saisis(w, Prise.LOuverture(dossier.maison.murs[mur].ouvertures[rang]));
            UnMeuble(rang) => {
                let m = dossier.maison.meubles[rang];
                saisis(w, Prise.LeMeuble(rang, Vecteur { x: m.x, y: m.y }.moins(ici)));
            }
        }
    }

    // Ce qui se trouve sous la souris.
    method(Choix) sous(ici: Vecteur) {
        let p = dossier.plan;
        if (let i = p.murEn(ici, 3 / vue.echelle)) {
            let m = p.maison.murs[i];
            let t = ici.moins(exact(m.a)).scalaire(exact(m.b).moins(exact(m.a)).unite());
            for (let k, o in m.ouvertures) { if (let place = p.placeDe(i, o) && t >= place.x && t <= place.y) { return Choix.UneOuverture(i, k); } }
            return Choix.UnMur(i);
        }
        // Le plus haut est au-dessus.
        var trouve = -1;
        for (let i, m in p.maison.meubles) { if (m.couvre(ici) && (trouve < 0 || m.hauteur >= p.maison.meubles[trouve].hauteur)) { trouve = i; } }
        if (trouve >= 0) { return Choix.UnMeuble(trouve); }
        return if (p.salleEn(ici) == null) Choix.Rien else Choix.UneSalle(arrondi(ici));
    }

    // --- Tirer ---

    private method tire(w: Window, ici: Vecteur) {
        if (abs(w.mouseX - pressX) + abs(w.mouseY - pressY) > 4) { aBouge = true; }
        let estFini = !w.isMouseDown() && !w.isMouseDown(MouseButton.Middle) && !w.isMouseDown(MouseButton.Right);
        if (prise is Feuille(x, y)) {
            if (aBouge) { vue.x -= (w.mouseX - x) / vue.echelle; vue.y -= (w.mouseY - y) / vue.echelle; prise = Prise.Feuille(w.mouseX, w.mouseY); }
        } else if (aBouge) {
            // On repart à chaque fois de la maison du début : ce que l'on voit est ce que l'on aura.
            dossier.montre(fromJson<Maison>(avant));
            deplace(w, ici);
        }
        if (w.wasPressed(Key.Escape)) { dossier.montre(fromJson<Maison>(avant)); prise = Prise.Rien; return; }
        if (!estFini) { return; }
        let texte = match (prise) {
            Coin(la) => "Coin déplacé"; LeMur(rang, depuis) => "Mur déplacé"; LOuverture(o) => "${nomDuGenre(o.genre)} déplacée"; LeMeuble(rang, ecart) => "Meuble déplacé";
            Rectangle(depuis) => "Pièce ajoutée"; else => "";
        };
        let estUnePiece = prise is Rectangle;
        prise = Prise.Rien;
        if (texte != "") { dossier.retiens(avant, texte, ""); }
        if (estUnePiece && aBouge) {
            choix = if (let s = dossier.plan.salleEn(milieuDuGeste) && toJson(dossier.maison) != avant) Choix.UneSalle(arrondi(s.milieu)) else Choix.Rien;
            if (choix is UneSalle) { outil = Outil.Choisir; }
        }
    }
    private var milieuDuGeste: Vecteur = Vecteur { x: 0, y: 0 };

    private method deplace(w: Window, ici: Vecteur) {
        let estLibre = w.isDown(Key.Shift);
        let m = dossier.maison;
        match (prise) {
            Coin(la) => {
                let vers = aimante(dossier.plan, ici, null, false, presDe(), [la]);
                m.deplaceBouts([la], vers.x - la.x, vers.y - la.y);
                m.noue();
                m.recentre();
                dossier.montre(m);
                choix = Choix.Rien;
                for (let i, n in dossier.maison.murs) { if (n.a == vers || n.b == vers) { choix = Choix.UnMur(i); break; } }
            }
            LeMur(rang, depuis) => {
                let mur = m.murs[rang];
                let milieu = exact(mur.a).plus(exact(mur.b)).fois(0.5);
                let ecart = ici.moins(depuis);
                let n = exact(mur.b).moins(exact(mur.a)).unite().cote();
                var pas = n.fois(ecart.scalaire(n));                       // un mur ne va que devant ou derrière lui
                if (abs(n.x) < 0.001 || abs(n.y) < 0.001) {
                    let ceux = m.alignes(rang).map(i => [m.murs[i].a, m.murs[i].b]).flatten();
                    let vers = aimante(dossier.plan, exact(mur.a).plus(pas), null, false, presDe(), ceux);
                    pas = Vecteur { x: if (abs(n.x) < 0.001) 0 else vers.x - mur.a.x, y: if (abs(n.y) < 0.001) 0 else vers.y - mur.a.y };
                }
                m.deplaceMur(rang, round(pas.x), round(pas.y));
                dossier.montre(m);
                choix = if (let i = dossier.plan.murEn(milieu.plus(pas), 3)) Choix.UnMur(i) else Choix.Rien;
            }
            LOuverture(o) => {
                let tenue = match (choix) { UneOuverture(i, k) => [i, k]; else => { return; } };
                let mur = tenue[0]; let rang = tenue[1];
                let versLe = dossier.plan.murEn(ici, 60) ?? return;
                m.murs[mur].ouvertures.removeAt(rang);
                if (let posee = glisse(dossier.plan, versLe, tournee(o, versLe, ici, versLe == mur), ici, -1)) {
                    m.murs[versLe].ouvertures.push(posee);
                    choix = Choix.UneOuverture(versLe, m.murs[versLe].ouvertures.length - 1);
                } else { m.murs[mur].ouvertures.insert(rang, o); choix = Choix.UneOuverture(mur, rang); }
                dossier.montre(m);
            }
            LeMeuble(rang, ecart) => {
                let ce = m.meubles[rang];
                let ou = ici.plus(ecart);
                if (estLibre) { m.meubles[rang].x = round(ou.x); m.meubles[rang].y = round(ou.y); }
                else { m.meubles[rang] = range(dossier.plan, ce, dossier.magasin.modele(ce.sorte), ou, sansLui(m.meubles, rang)); }
                dossier.montre(m);
            }
            Rectangle(depuis) => {
                let vers = aimante(dossier.plan, ici, null, false, presDe(), []);
                if (abs(vers.x - depuis.x) < 40 || abs(vers.y - depuis.y) < 40) { return; }
                let coins = [depuis, Endroit { x: vers.x, y: depuis.y }, vers, Endroit { x: depuis.x, y: vers.y }];
                for (let i in 0..3) { m.ajouteMur(coins[i], coins[(i + 1) % 4]); }
                milieuDuGeste = exact(depuis).plus(exact(vers)).fois(0.5);
                dossier.montre(m);
            }
            else => {}
        }
    }

    private method(Meuble[]) sansLui(tous: Meuble[], rang: int) { let autres = tous.copy(); autres.removeAt(rang); return autres; }

    // Une porte s'ouvre du côté où est la souris.
    private method(Ouverture) tournee(o: Ouverture, mur: int, ici: Vecteur, estLeMeme: bool) {
        if (!(o.genre is Porte) || estLeMeme) { return o; }
        let m = dossier.maison.murs[mur];
        return o with { autreCote: exact(m.b).moins(exact(m.a)).croix(ici.moins(exact(m.a))) < 0 };
    }

    // --- Tracer un mur ---

    private method(Endroit) bout(w: Window, ici: Vecteur) {
        let depuis = debut;
        let vers = aimante(dossier.plan, ici, depuis, !w.isDown(Key.Shift), presDe(), []);
        // Une longueur tapée au clavier l'emporte, dans la direction de la souris.
        if (let cm = longueurSaisie() && depuis != null) {
            let d = exact(vers).moins(exact(depuis));
            if (d.taille() > 0) { return arrondi(exact(depuis).plus(d.unite().fois(cm))); }
        }
        return vers;
    }

    private method(double?) longueurSaisie() {
        let n = saisie.replace(",", ".").toDouble() ?? return null;
        return if (n >= 0.1 && n <= 100) n * 100 else null;
    }

    private method traceLeMur(w: Window, ici: Vecteur) {
        let vers = bout(w, ici);
        let depuis = debut;
        saisie = "";
        if (depuis == null) { debut = vers; return; }
        if (depuis == vers) { debut = null; return; }
        let estArrive = dossier.maison.murs.any(m => m.a == vers || m.b == vers) || dossier.plan.murEn(exact(vers), 0) != null;
        dossier.change("Mur ajouté", "", () => { dossier.maison.ajouteMur(depuis, vers); });
        debut = if (estArrive) null else vers;          // il a rejoint les autres : le suivant partira d'ailleurs
    }

    // --- Portes et fenêtres ---

    private method perce(ici: Vecteur) {
        let mur = dossier.plan.murEn(ici, presDe() * 1.5) ?? { dossier.dis("Cliquez sur un mur", 3); return; };
        let o = glisse(dossier.plan, mur, tournee(ouverture, mur, ici, false), ici, -1) ?? { dossier.dis("Il n'y a pas la place ici", 3); return; };
        dossier.change("${nomDuGenre(o.genre)} ajoutée", "", () => { dossier.maison.murs[mur].ouvertures.push(o); });
    }

    // --- Meubles ---

    method choisisUnMeuble(m: Modele) {
        enMain = Meuble { sorte: m.nom, x: 0, y: 0, largeur: m.largeur, profondeur: m.profondeur, hauteur: m.hauteur };
    }

    private method depose(ici: Vecteur) {
        let m = enMain ?? { dossier.dis("Choisissez d'abord un meuble, à droite", 3); return; };
        let pose = range(dossier.plan, m, dossier.magasin.modele(m.sorte), ici, dossier.maison.meubles);
        dossier.change("Meuble posé", "", () => { dossier.maison.meubles.push(pose); });
    }

    method tourne(angle: int) {
        if (let m = enMain) { enMain = m with { angle: (m.angle + angle + 360) % 360 }; }
        if (choix is UnMeuble(rang)) {
            dossier.change("Meuble tourné", "angle ${rang}", () => { let m = dossier.maison.meubles[rang]; dossier.maison.meubles[rang].angle = (m.angle + angle + 360) % 360; });
        }
    }

    method copie() {
        let m = match (choix) { UnMeuble(rang) => dossier.maison.meubles[rang]; else => { return; } };
        let sens = direction(m.angle);
        dossier.change("Meuble copié", "", () => { dossier.maison.meubles.push(m with { x: m.x + round(sens.x * m.largeur), y: m.y + round(sens.y * m.largeur) }); });
        choix = Choix.UnMeuble(dossier.maison.meubles.length - 1);
    }

    method supprime() {
        let m = dossier.maison;
        match (choix) {
            Rien => return;
            UnMur(rang) => dossier.change("Mur supprimé", "", () => { m.murs.removeAt(rang); m.noue(); });
            UneOuverture(mur, rang) => dossier.change("${nomDuGenre(m.murs[mur].ouvertures[rang].genre)} supprimée", "", () => { m.murs[mur].ouvertures.removeAt(rang); });
            UnMeuble(rang) => dossier.change("Meuble supprimé", "", () => { m.meubles.removeAt(rang); });
            UneSalle(la) => {
                let s = salle() ?? return;
                // Ses murs, sauf ceux d'une autre pièce, et ses meubles.
                let autres = dossier.plan.salles.filter(t => t != s).map(t => t.contour.bords.map(b => b.mur)).flatten();
                let siens = s.contour.bords.map(b => b.mur).filter(i => i >= 0 && !autres.contains(i));
                dossier.change("« ${s.piece.nom} » supprimée", "", () => {
                    for (let i in m.murs.length - 1..0 by -1) { if (siens.contains(i)) { m.murs.removeAt(i); } }
                    for (let i in m.meubles.length - 1..0 by -1) { if (s.contient(Vecteur { x: m.meubles[i].x, y: m.meubles[i].y })) { m.meubles.removeAt(i); } }
                    if (siens.length > 0) { for (let i in m.pieces.length - 1..0 by -1) { if (m.pieces[i] == s.piece) { m.pieces.removeAt(i); } } }
                    m.noue();
                });
            }
        }
        choix = Choix.Rien;
    }

    // --- Clavier ---

    private method clavier(page: Page, ici: Vecteur) {
        let w = page.window;
        if (w.isTyping() || w.isDown(Key.Control)) { return; }
        if (outil is Mur && debut != null) {
            for (let c in w.typed) { if (c >= '0' && c <= '9' || c is ',' or '.') { saisie += "${c}"; } }
            if (page.wasTyped(Key.Backspace) && saisie != "") { saisie = saisie.substring(0, saisie.length - 1); return; }
            if (page.wasTyped(Key.Enter) && saisie != "") { traceLeMur(w, ici); return; }
        }
        if (page.wasTyped(Key.Escape)) {
            if (debut != null) { debut = null; saisie = ""; } else if (enMain != null) { enMain = null; }
            else if (!(outil is Choisir)) { prends(Outil.Choisir); } else { choix = Choix.Rien; }
        }
        if (page.wasTyped(Key.R)) { tourne(if (w.isDown(Key.Shift)) 15 else 90); }
        if (page.wasTyped(Key.Delete) || page.wasTyped(Key.Backspace)) { supprime(); }
        if (page.wasTyped(Key.Home)) { vue.cadre(dossier.maison); }
        if (choix is UnMeuble(rang)) {
            let pas = if (w.isDown(Key.Shift)) 1 else 5;
            let dx = (if (page.wasTyped(Key.Right)) pas else 0) - (if (page.wasTyped(Key.Left)) pas else 0);
            let dy = (if (page.wasTyped(Key.Down)) pas else 0) - (if (page.wasTyped(Key.Up)) pas else 0);
            if (dx != 0 || dy != 0) { dossier.change("Meuble déplacé", "fleche ${rang}", () => { dossier.maison.meubles[rang].x += dx; dossier.maison.meubles[rang].y += dy; }); }
        }
    }

    // --- Dessiner ---

    method dessine(page: Page) {
        let w = page.window;
        let d = Dessin { toile: w, vue: vue, magasin: dossier.magasin };
        let p = dossier.plan;
        d.quadrillage();
        d.maison(p);
        montreLeChoix(d, p);
        if (p.maison.murs.length == 0 && debut == null) { invite(page); }
        if (!page.isOver(vue.zone) || !(prise is Rien)) { return; }
        let ici = vue.surPlan(w.mouseX, w.mouseY);
        match (outil) {
            Choisir => survole(d, p, ici);
            Piece => montreLeCoin(d, aimante(p, ici, null, false, presDe(), []));
            Mur => {
                let vers = bout(w, ici);
                if (let depuis = debut && depuis != vers) {
                    d.trait(exact(depuis), exact(vers), max(3, 10 * vue.echelle), rgb(46, 98, 214, 150));
                    d.cote(exact(depuis), exact(vers), 22, depuis.loinDe(vers), accent());
                }
                montreLeCoin(d, vers);
            }
            Porte, Fenetre => {
                let mur = p.murEn(ici, presDe() * 1.5) ?? return;
                if (let o = glisse(p, mur, tournee(ouverture, mur, ici, false), ici, -1)) { d.ouverture(p, mur, o, accent()); montreLesEcarts(d, p, mur, o); }
            }
            Meuble => { if (let m = enMain) { d.meuble(range(p, m, dossier.magasin.modele(m.sorte), ici, dossier.maison.meubles), true); } }
        }
    }

    // Ce qu'un clic choisirait.
    private method survole(d: Dessin, p: Plan, ici: Vecteur) {
        let pale = rgb(46, 98, 214, 90);
        match (sous(ici)) {
            UnMur(rang) => d.forme(p.tranche(rang, 0, p.maison.murs[rang].longueur()), pale);
            UneOuverture(mur, rang) => d.ouverture(p, mur, p.maison.murs[mur].ouvertures[rang], accent());
            UnMeuble(rang) => { let m = p.maison.meubles[rang]; d.tour(rectangle(m.x, m.y, m.angle, 0, 0, m.largeur + 6, m.profondeur + 6), 2, pale); }
            else => {}
        }
    }

    private method montreLeCoin(d: Dessin, e: Endroit) {
        let v = vue.surEcran(exact(e));
        d.toile.circle(v.x, v.y, 6, Color.White);
        d.toile.circle(v.x, v.y, 6, 2, accent());
    }

    // Ce qui reste du mur de chaque côté d'une ouverture.
    private method montreLesEcarts(d: Dessin, p: Plan, mur: int, o: Ouverture) {
        let place = p.placeDe(mur, o) ?? return;
        let m = p.maison.murs[mur];
        let sens = exact(m.b).moins(exact(m.a)).unite();
        let libre = p.libre(mur);
        let la = (t: double) => exact(m.a).plus(sens.fois(t));
        let recul = 12 + p.epaisseurs[mur] / 2.0 * vue.echelle;
        for (let c in [[libre.x, place.x], [place.x, place.y], [place.y, libre.y]]) {
            if ((c[1] - c[0]) * vue.echelle > 34) { d.cote(la(c[0]), la(c[1]), recul, c[1] - c[0], accent()); }
        }
    }

    // Les mesures d'une pièce, le long de ses murs.
    private method montreLesCotes(d: Dessin, s: Salle) {
        if (let c = s.cotes()) {
            // Un rectangle n'en a que deux.
            let p = s.contour.points();
            let coin = Vecteur { x: p.map(v => v.x).min()!, y: p.map(v => v.y).min()! };
            d.cote(coin, coin.plus(Vecteur { x: c.x, y: 0 }), 16, c.x, accent());
            d.cote(coin.plus(Vecteur { x: 0, y: c.y }), coin, 16, c.y, accent());
            return;
        }
        for (let b in s.contour.bords) {
            let long = b.vers.moins(b.de).taille();
            if (long * vue.echelle > 44) { d.cote(b.de, b.vers, 16, long, accent()); }
        }
    }

    private method montreLeChoix(d: Dessin, p: Plan) {
        if (prise is Rectangle(depuis)) { if (let s = p.salleEn(milieuDuGeste)) { montreLesCotes(d, s); } return; }
        match (choix) {
            Rien => return;
            UnMur(rang) => {
                if (rang >= p.maison.murs.length) { return; }
                let m = p.maison.murs[rang];
                d.forme(p.tranche(rang, 0, m.longueur()), rgb(46, 98, 214, 170));
                for (let o in m.ouvertures) { d.ouverture(p, rang, o, accent()); }
                for (let s in p.salles) { if (s.contour.bords.any(b => b.mur == rang)) { montreLesCotes(d, s); } }
                montreLeCoin(d, m.a);
                montreLeCoin(d, m.b);
            }
            UneOuverture(mur, rang) => {
                if (mur >= p.maison.murs.length || rang >= p.maison.murs[mur].ouvertures.length) { return; }
                let o = p.maison.murs[mur].ouvertures[rang];
                d.ouverture(p, mur, o, accent());
                montreLesEcarts(d, p, mur, o);
            }
            UnMeuble(rang) => {
                if (rang >= p.maison.meubles.length) { return; }
                let m = p.maison.meubles[rang];
                d.meuble(m, true);
                // Où est son devant.
                let sens = direction(m.angle).cote();
                let bout = Vecteur { x: m.x, y: m.y }.plus(sens.fois(m.profondeur / 2.0 + 4));
                let pointe = bout.plus(sens.fois(9 / vue.echelle));
                let cote = sens.cote().fois(7 / vue.echelle);
                d.forme([bout.plus(cote), pointe, bout.moins(cote)], accent());
            }
            UneSalle(la) => {
                let s = salle() ?? return;
                d.tour(s.contour.points(), 3, accent());
                montreLesCotes(d, s);
            }
        }
    }

    // Sur une feuille blanche.
    private method invite(page: Page) {
        let w = page.window;
        let z = vue.zone;
        let y = z.y + z.height / 2 - 70;
        w.textCenter(area(z.x, y, z.width, 30), "Une feuille blanche", 24, ink());
        w.textCenter(area(z.x, y + 40, z.width, 24), "Prenez l'outil « Pièce » et tirez un rectangle : un carreau fait un mètre.", 16, paleInk());
        if (!(outil is Choisir)) { return; }
        if (page.button(area(z.x + z.width / 2 - 190, y + 84, 180, 38), "Dessiner une pièce", Style.Strong)) { prends(Outil.Piece); }
        if (page.button(area(z.x + z.width / 2 + 10, y + 84, 180, 38), "Voir un exemple", Style.Plain)) { dossier.prendsLExemple(); vue.cadre(dossier.maison); }
    }
}
