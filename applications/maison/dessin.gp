// Le plan vu d'en haut, sur la fenêtre ou sur une image.
import catalogue;
import elements;
import modele;
import plan;

// Quelle partie du plan se voit, et à quelle échelle.
class Vue {
    var zone: Area;                 // là où il se dessine
    var x: double = 0;              // l'endroit du plan au milieu de cette zone
    var y: double = 0;
    var echelle: double = 0.6;      // des pixels par centimètre

    method(Vecteur) surEcran(v: Vecteur) {
        return Vecteur { x: zone.x + zone.width / 2 + (v.x - x) * echelle, y: zone.y + zone.height / 2 + (v.y - y) * echelle };
    }
    method(Vecteur) surPlan(px: double, py: double) {
        return Vecteur { x: x + (px - zone.x - zone.width / 2) / echelle, y: y + (py - zone.y - zone.height / 2) / echelle };
    }

    // Montre toute la maison.
    method cadre(maison: Maison) {
        let bouts = maison.murs.map(m => [m.a, m.b]).flatten() + maison.meubles.map(m => Endroit { x: m.x, y: m.y });
        if (bouts.length == 0) { x = 0; y = 0; echelle = 0.6; return; }
        let g = bouts.map(b => b.x).min()!; let d = bouts.map(b => b.x).max()!;
        let h = bouts.map(b => b.y).min()!; let b = bouts.map(b => b.y).max()!;
        x = (g + d) / 2.0;
        y = (h + b) / 2.0;
        echelle = max(0.1, min(min(zone.width / (d - g + 260.0), zone.height / (b - h + 260.0)), 1.6));
    }

    // Approche ou éloigne, sans que l'endroit sous la souris ne bouge.
    method zoome(crans: double, px: double, py: double) {
        let avant = surPlan(px, py);
        echelle = max(0.08, min(echelle * pow(1.15, crans), 4));
        let apres = surPlan(px, py);
        x += avant.x - apres.x;
        y += avant.y - apres.y;
    }
}

method(Color) encre() { return rgb(44, 50, 64); }

// Un angle droit, à ce nombre près de quarts de tour ? L'arrondi des sinus se verrait dans les noms des côtés.
method(Vecteur) direction(angle: double) { return Vecteur { x: cos(angle * PI / 180), y: sin(angle * PI / 180) }; }

// Les quatre coins d'un rectangle tourné autour de (cx, cy), dont le milieu est à (x, z) de là.
method(Vecteur[]) rectangle(cx: double, cy: double, angle: double, x: double, z: double, largeur: double, profondeur: double) {
    let d = direction(angle);
    let c = d.cote();
    let milieu = Vecteur { x: cx, y: cy }.plus(d.fois(x)).plus(c.fois(z));
    let l = d.fois(largeur / 2);
    let p = c.fois(profondeur / 2);
    return [milieu.moins(l).moins(p), milieu.plus(l).moins(p), milieu.plus(l).plus(p), milieu.moins(l).plus(p)];
}

class Dessin {
    let toile: Canvas;
    let vue: Vue;
    let magasin: Magasin;

    method(double[]) points(tous: Vecteur[]) { return tous.map(v => { let p = vue.surEcran(v); return [p.x, p.y]; }).flatten(); }
    method forme(tous: Vecteur[], c: Color) { toile.polygon(points(tous), c); }
    method tour(tous: Vecteur[], epaisseur: double, c: Color) { toile.polygon(points(tous), epaisseur, c); }
    method trait(a: Vecteur, b: Vecteur, epaisseur: double, c: Color) {
        let p = vue.surEcran(a); let q = vue.surEcran(b);
        toile.line(p.x, p.y, q.x, q.y, epaisseur, c);
    }

    // Une feuille quadrillée : un trait par mètre, et d'autres entre eux quand on est assez près.
    method quadrillage() {
        let z = vue.zone;
        toile.rect(z.x, z.y, z.width, z.height, Color.White);
        for (let pas in [10, 50, 100, 500]) {
            let large = pas * vue.echelle;
            if (large < 9) { continue; }
            let c = match (pas) { 10 => rgb(245, 246, 249); 50 => rgb(240, 242, 246); 100 => rgb(229, 232, 239); else => rgb(212, 217, 228); };
            let debut = vue.surPlan(z.x, z.y);
            var x = ceil(debut.x / pas) * pas;
            while (vue.surEcran(Vecteur { x: x, y: 0 }).x < z.right()) { let e = vue.surEcran(Vecteur { x: x, y: 0 }).x; toile.line(e, z.y, e, z.bottom(), 1, c); x += pas; }
            var y = ceil(debut.y / pas) * pas;
            while (vue.surEcran(Vecteur { x: 0, y: y }).y < z.bottom()) { let e = vue.surEcran(Vecteur { x: 0, y: y }).y; toile.line(z.x, e, z.right(), e, 1, c); y += pas; }
        }
    }

    method maison(p: Plan) {
        for (let s in p.salles) { forme(s.contour.points(), couleurDuSol(s.piece.sol)); }
        // Le plus bas d'abord : une chaise passe sous la table, et un placard au-dessus du plan de travail.
        let meubles = p.maison.meubles.copy();
        meubles.sortBy(m => m.hauteur);
        for (let m in meubles) { meuble(m, false); }
        murs(p);
        for (let i, m in p.maison.murs) { for (let o in m.ouvertures) { ouverture(p, i, o, encre()); } }
        for (let s in p.salles) { nom(s); }
    }

    private method murs(p: Plan) {
        for (let c in p.contours()) {
            for (let b in c.bords) {
                let moitie = [b.axeDe, b.de, b.vers, b.axeVers];
                forme(moitie, encre());
                tour(moitie, 1, encre());           // aucun trait clair entre deux moitiés
            }
        }
    }

    method ouverture(p: Plan, i: int, o: Ouverture, c: Color) {
        let place = p.placeDe(i, o) ?? return;
        let t = p.tranche(i, place.x, place.y);
        let fin = max(1, vue.echelle * 2);
        forme(t, Color.White);
        if (!(o.genre is Porte)) {
            tour(t, fin, c);
            let milieu = [t[0].plus(t[3]).fois(0.5), t[1].plus(t[2]).fois(0.5)];
            trait(milieu[0], milieu[1], fin, c);
            if (o.genre is Baie) { trait(t[0].plus(t[1]).fois(0.5), t[3].plus(t[2]).fois(0.5), fin, c); }
            return;
        }
        // Une porte ouverte, et le chemin qu'elle fait.
        let cote = if (o.autreCote) [t[3], t[2]] else [t[0], t[1]];
        let gond = if (o.autreSens) cote[1] else cote[0];
        let bout = if (o.autreSens) cote[0] else cote[1];
        let sort = (if (o.autreCote) t[3].moins(t[0]) else t[0].moins(t[3])).unite().fois(o.largeur);
        trait(gond, gond.plus(sort), fin * 1.6, c);
        var avant = bout;
        for (let k in 1..12) {
            let a = k * PI / 24;
            let v = gond.plus(bout.moins(gond).fois(cos(a))).plus(sort.fois(sin(a)));
            trait(avant, v, 1, c);
            avant = v;
        }
        trait(t[0], t[3], fin, c);
        trait(t[1], t[2], fin, c);
    }

    method meuble(m: Meuble, estChoisi: bool) {
        let blocs = magasin.blocs(m).copy();
        blocs.sortBy(b => b.bas + b.hauteur);
        let c = if (estChoisi) accent() else rgb(118, 124, 138);
        let d = direction(m.angle);
        for (let b in blocs) {
            if (min(b.largeur, b.profondeur) * vue.echelle < 1.5) { continue; }
            let clair = melange(b.couleur, Color.White, 0.55);
            if (b.forme is Boite) {
                let r = rectangle(m.x, m.y, m.angle, b.x, b.z, b.largeur, b.profondeur);
                forme(r, clair);
                tour(r, 1, c);
            } else {
                let v = vue.surEcran(Vecteur { x: m.x, y: m.y }.plus(d.fois(b.x)).plus(d.cote().fois(b.z)));
                toile.circle(v.x, v.y, b.largeur / 2 * vue.echelle, clair);
                toile.circle(v.x, v.y, b.largeur / 2 * vue.echelle, 1, c);
            }
        }
        if (estChoisi) { tour(rectangle(m.x, m.y, m.angle, 0, 0, m.largeur + 8, m.profondeur + 8), 2, accent()); }
    }

    private method nom(s: Salle) {
        let v = vue.surEcran(s.milieu);
        let place = s.contour.loinDuBord(s.milieu) * vue.echelle;
        if (place < 16) { return; }
        let taille = max(11, min(17, 9 + vue.echelle * 10));
        let surface = "${enChiffres(s.surface())} m²";
        let large = max(toile.textWidth(s.piece.nom, taille), toile.textWidth(surface, taille - 2)) + 12;
        toile.roundRect(v.x - large / 2, v.y - taille * 1.25, large, taille * 2.6, 6, rgb(255, 255, 255, 215));
        toile.text(v.x - toile.textWidth(s.piece.nom, taille) / 2, v.y - taille * 1.15, s.piece.nom, taille, ink());
        toile.text(v.x - toile.textWidth(surface, taille - 2) / 2, v.y + taille * 0.12, surface, taille - 2, paleInk());
    }

    // La longueur d'un mur, écrite le long de celui-ci, de ce côté.
    method cote(a: Vecteur, b: Vecteur, recul: double, longueur: double, c: Color) {
        let d = b.moins(a).unite();
        let e = d.cote().fois(recul / vue.echelle);
        trait(a.plus(e), b.plus(e), 1, c);
        for (let bout in [a, b]) { trait(bout.plus(e.fois(0.8)), bout.plus(e.fois(1.2)), 1, c); }
        let mots = enMetres(longueur);
        let v = vue.surEcran(a.plus(b).fois(0.5).plus(e));
        let large = toile.textWidth(mots, 14) + 8;
        toile.rect(v.x - large / 2, v.y - 10, large, 20, Color.White);
        toile.text(v.x - large / 2 + 4, v.y - 9, mots, 14, c);
    }
}

method(Color) couleurDuSol(s: Sol) {
    return match (s) { Parquet => rgb(246, 236, 220); Carrelage => rgb(232, 237, 242); Moquette => rgb(236, 232, 240); Beton => rgb(234, 234, 234); };
}

method(Color) melange(a: Color, b: Color, part: double) {
    let n = (x: int, y: int) => round(x + (y - x) * part);
    return rgb(n(a.red(), b.red()), n(a.green(), b.green()), n(a.blue(), b.blue()));
}

// Toute la maison sur une image, avec ses mesures.
method(Canvas) feuille(maison: Maison, largeur: int, hauteur: int) {
    let toile = Canvas(largeur, hauteur);
    toile.clear(Color.White);
    let vue = Vue { zone: area(0, 40, largeur, hauteur - 40) };
    vue.cadre(maison);
    let p = Plan(maison);
    let d = Dessin { toile: toile, vue: vue, magasin: Magasin { } };
    d.maison(p);
    // Les mesures, au-delà des murs de dehors.
    for (let c in p.dehors) {
        for (let b in c.bords) { if (b.mur >= 0 && b.vers.moins(b.de).taille() > 60) { d.cote(b.de, b.vers, 22, b.vers.moins(b.de).taille(), paleInk()); } }
    }
    toile.text(24, 16, maison.nom, 24, ink());
    toile.textRight(largeur - 24, 20, "${enChiffres(p.salles.map(s => s.surface()).sum())} m²", 20, paleInk());
    return toile;
}
