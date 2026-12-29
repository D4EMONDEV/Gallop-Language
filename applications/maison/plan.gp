// La géométrie d'un plan : les murs se coupent, ont une épaisseur, et entourent des pièces.
import modele;

private let DEHORS = 30;        // l'épaisseur d'un mur qui donne dehors
private let DEDANS = 10;        // et de celui qui sépare deux pièces
private let LOIN = 1e12;

// Un endroit exact, ou un chemin de l'un à l'autre.
struct Vecteur {
    x: double;
    y: double;

    method(Vecteur) plus(v: Vecteur) { return Vecteur { x: x + v.x, y: y + v.y }; }
    method(Vecteur) moins(v: Vecteur) { return Vecteur { x: x - v.x, y: y - v.y }; }
    method(Vecteur) fois(k: double) { return Vecteur { x: x * k, y: y * k }; }
    method(double) scalaire(v: Vecteur) { return x * v.x + y * v.y; }
    method(double) croix(v: Vecteur) { return x * v.y - y * v.x; }
    method(double) taille() { return sqrt(x * x + y * y); }
    method(Vecteur) unite() { let t = taille(); return if (t > 0) fois(1 / t) else Vecteur { x: 1, y: 0 }; }
    method(Vecteur) cote() { return Vecteur { x: -y, y: x }; }      // un quart de tour dans le sens d'une montre, sur la feuille
}

method(Vecteur) exact(e: Endroit) { return Vecteur { x: e.x, y: e.y }; }
method(Endroit) arrondi(v: Vecteur) { return Endroit { x: round(v.x), y: round(v.y) }; }

// Une face d'un mur, vue du côté où elle est : ce que l'on peint.
struct Bord {
    mur: int;               // -1 pour le bout d'un mur qui ne touche rien
    de: Vecteur;
    vers: Vecteur;
    axeDe: Vecteur;         // au milieu du mur, là où il commence et là où il finit
    axeVers: Vecteur;
}

// Le tour d'une pièce, ou celui d'un groupe de murs vu de dehors.
class Contour {
    let bords: Bord[];
    let aire: double;       // en centimètres carrés ; négative vue de dehors

    method(Vecteur[]) points() { return bords.map(b => b.de); }

    method(bool) contient(v: Vecteur) {
        var dedans = false;
        for (let b in bords) {
            if ((b.de.y > v.y) != (b.vers.y > v.y) && v.x < (b.vers.x - b.de.x) * (v.y - b.de.y) / (b.vers.y - b.de.y) + b.de.x) { dedans = !dedans; }
        }
        return dedans;
    }

    // Les mêmes coins, éloignés d'autant du côté où l'on est.
    method(Vecteur[]) elargi(recul: double) {
        let faces = bords.filter(b => b.vers.moins(b.de).taille() > 0.5);
        let n = faces.length;
        return (0..<n).map(i => {
            let d1 = faces[i].vers.moins(faces[i].de).unite();
            let d2 = faces[(i + 1) % n].vers.moins(faces[(i + 1) % n].de).unite();
            let p1 = faces[i].vers.plus(d1.cote().fois(recul));
            let p2 = faces[i].vers.plus(d2.cote().fois(recul));
            let croix = d1.croix(d2);
            return if (abs(croix) < 0.05) p1 else p1.plus(d1.fois(p2.moins(p1).croix(d2) / croix));
        });
    }

    // Jusqu'où l'on va dans cette direction avant de toucher un mur, sans compter les portes.
    method(double) jusquAuBord(v: Vecteur, sens: Vecteur) {
        var loin = LOIN;
        for (let b in bords) {
            let chemin = b.vers.moins(b.de);
            let croix = sens.croix(chemin);
            if (abs(croix) < 0.000001) { continue; }
            let t = b.de.moins(v).croix(chemin) / croix;
            let u = b.de.moins(v).croix(sens) / croix;
            if (t > 0 && u >= 0 && u <= 1) { loin = min(loin, t); }
        }
        return loin;
    }

    // Jusqu'au mur le plus proche.
    method(double) loinDuBord(v: Vecteur) { return bords.map(b => loinDe(v, b.de, b.vers)).min() ?? 0; }
}

// D'un point à un trait.
method(double) loinDe(v: Vecteur, de: Vecteur, vers: Vecteur) {
    let chemin = vers.moins(de);
    let carre = chemin.scalaire(chemin);
    let t = if (carre == 0) 0.0 else max(0, min(1, v.moins(de).scalaire(chemin) / carre));
    return v.moins(de.plus(chemin.fois(t))).taille();
}

class Salle {
    let contour: Contour;
    let trous: Contour[] = [];      // les murs isolés qui s'y trouvent
    var piece: Piece;
    var milieu: Vecteur;            // où écrire son nom : loin des murs

    // En mètres carrés, sans les murs.
    method(double) surface() { return (contour.aire + (trous.map(t => t.aire).sum())) / 10000; }
    method(bool) contient(v: Vecteur) { return contour.contient(v) && !trous.any(t => t.contient(v)); }

    // Sa largeur et sa hauteur sur la feuille, si elle est rectangulaire ; null sinon.
    method(Vecteur?) cotes() {
        let p = contour.points();
        let g = p.map(v => v.x).min()!; let d = p.map(v => v.x).max()!;
        let h = p.map(v => v.y).min()!; let b = p.map(v => v.y).max()!;
        return if (abs((d - g) * (b - h) - contour.aire) < 200) Vecteur { x: d - g, y: b - h } else null;
    }
}

// Un morceau de mur, du demi-tour `sens` compris : chaque mur se longe dans les deux sens, et chaque côté borde une pièce, ou le dehors.
private struct Arete { mur: int; de: Endroit; vers: Endroit; }

// Tout ce que l'on déduit des murs d'une maison.
class Plan {
    let maison: Maison;
    let salles: Salle[] = [];
    let dehors: Contour[] = [];
    let epaisseurs: int[] = [];     // de chaque mur
    private var aretes: Arete[] = [];

    constructor(maison: Maison) {
        this.maison = maison;
        for (let i, m in maison.murs) {
            aretes.push(Arete { mur: i, de: m.a, vers: m.b });
            aretes.push(Arete { mur: i, de: m.b, vers: m.a });
        }
        let suivantes = suis();
        // Une première fois sans épaisseur, pour savoir quels murs donnent dehors.
        let tours = parcours(suivantes);
        let bruts = tours.map(t => contour(t.map(a => face(a, exact(aretes[a].de), exact(aretes[a].vers)))));
        for (let _ in maison.murs) { epaisseurs.push(DEDANS); }
        for (let i, c in bruts) {
            if (c.aire > 0 || dans(bruts, c) != null) { continue; }
            for (let a in tours[i]) { epaisseurs[aretes[a].mur] = DEHORS; }
        }
        let places: Salle?[] = [];
        for (let i, t in tours) {
            let fin = contour(epaissis(t));
            if (bruts[i].aire > 0) {
                let s = Salle { contour: fin, piece: Piece { la: Endroit { x: 0, y: 0 }, nom: "" }, milieu: Vecteur { x: 0, y: 0 } };
                places.push(s);
                if (fin.aire > 0) { salles.push(s); }
            } else { places.push(null); }
        }
        for (let i, c in bruts) {
            if (c.aire > 0) { continue; }
            let fin = contour(epaissis(tours[i]));
            if (let autour = dans(bruts, c)) { places[autour]?.trous.push(fin); } else { dehors.push(fin); }
        }
        for (let s in salles) { s.milieu = auLarge(s); }
        nomme();
    }

    // Le plus petit contour qui entoure celui-ci, vu de dehors.
    private method(int?) dans(tous: Contour[], c: Contour) {
        let v = c.bords[0].de;
        var trouve: int? = null;
        for (let i, autre in tous) {
            if (autre.aire <= 0 || autre.bords.any(b => loinDe(v, b.de, b.vers) < 0.5) || !autre.contient(v)) { continue; }
            if (trouve == null || autre.aire < tous[trouve].aire) { trouve = i; }
        }
        return trouve;
    }

    // Pour chaque côté de mur, celui qui le suit quand on garde la main dessus.
    private method(int[]) suis() {
        let partent: int[][Endroit] = [];
        for (let i, a in aretes) {
            if (!partent.contains(a.de)) { partent[a.de] = []; }
            partent[a.de]!.push(i);
        }
        for (let e, liste in partent) { liste.sortBy(i => angle(i)); }
        return (0..<aretes.length).map(i => {
            let liste = partent[aretes[i].vers]!;
            let retour = liste.indexOf(i ^ 1)!;             // le même mur, dans l'autre sens
            return liste[(retour + liste.length - 1) % liste.length];
        });
    }
    private method(double) angle(i: int) { return atan2(aretes[i].vers.y - aretes[i].de.y, aretes[i].vers.x - aretes[i].de.x); }

    private method(int[][]) parcours(suivantes: int[]) {
        let vues = [false; aretes.length];
        let tours: int[][] = [];
        for (let depart in 0..<aretes.length) {
            if (vues[depart]) { continue; }
            let tour: int[] = [];
            var a = depart;
            while (!vues[a]) { vues[a] = true; tour.push(a); a = suivantes[a]; }
            tours.push(tour);
        }
        return tours;
    }

    // Le même tour, reculé de la moitié de l'épaisseur de chaque mur : la face que l'on voit.
    private method(Bord[]) epaissis(tour: int[]) {
        let n = tour.length;
        let bouts: Vecteur[][] = [];            // ceux du coin où finit chaque mur : un, ou deux si le mur s'arrête là
        for (let k in 0..<n) { bouts.push(coin(tour[k], tour[(k + 1) % n])); }
        let bords: Bord[] = [];
        for (let k in 0..<n) {
            let avant = bouts[(k + n - 1) % n];
            let apres = bouts[k];
            bords.push(face(tour[k], avant.last(), apres[0]));
            if (apres.length > 1) {
                let la = exact(aretes[tour[k]].vers);
                bords.push(Bord { mur: -1, de: apres[0], vers: apres[1], axeDe: la, axeVers: la });
            }
        }
        return bords;
    }

    private method(Bord) face(a: int, de: Vecteur, vers: Vecteur) {
        return Bord { mur: aretes[a].mur, de: de, vers: vers, axeDe: exact(aretes[a].de), axeVers: exact(aretes[a].vers) };
    }

    private method(Vecteur[]) coin(i: int, j: int) {
        let d1 = exact(aretes[i].vers).moins(exact(aretes[i].de)).unite();
        let d2 = exact(aretes[j].vers).moins(exact(aretes[j].de)).unite();
        let e1 = epaisseurs[aretes[i].mur] / 2.0;
        let e2 = epaisseurs[aretes[j].mur] / 2.0;
        let la = exact(aretes[i].vers);
        let p1 = la.plus(d1.cote().fois(e1));
        let p2 = la.plus(d2.cote().fois(e2));
        let croix = d1.croix(d2);
        if (abs(croix) < 0.02) { return if (d1.scalaire(d2) > 0 && e1 == e2) [p1] else [p1, p2]; }
        let p = p1.plus(d1.fois(p2.moins(p1).croix(d2) / croix));
        return if (p.moins(la).taille() > 4 * max(e1, e2)) [p1, p2] else [p];       // une pointe trop fine serait trop longue
    }

    private method(Contour) contour(bords: Bord[]) {
        return Contour { bords: bords, aire: (bords.map(b => b.de.croix(b.vers)).sum()) / 2 };
    }

    // L'endroit de cette salle le plus loin de ses murs.
    private method(Vecteur) auLarge(s: Salle) {
        let p = s.contour.points();
        var g = p.map(v => v.x).min()!; var h = p.map(v => v.y).min()!;
        var l = p.map(v => v.x).max()! - g; var t = p.map(v => v.y).max()! - h;
        let centre = Vecteur { x: g + l / 2, y: h + t / 2 };
        var mieux = centre;
        var loin = -1.0;
        for (let tour in 0..3) {                // de plus en plus près
            for (let i in 0..10) { for (let j in 0..10) {
                let v = Vecteur { x: g + l * i / 10, y: h + t * j / 10 };
                if (!s.contient(v)) { continue; }
                // À égalité, le milieu : un couloir a son nom au centre.
                let d = min(s.contour.loinDuBord(v), s.trous.map(c => c.loinDuBord(v)).min() ?? LOIN) - v.moins(centre).taille() * 0.02;
                if (d > loin + 0.01) { loin = d; mieux = v; }
            } }
            l /= 4; t /= 4;
            g = mieux.x - l / 2; h = mieux.y - t / 2;
        }
        return mieux;
    }

    // Donne à chaque salle ce que l'on a dit d'elle.
    private method nomme() {
        for (let s in salles) {
            s.piece = maison.pieces.find(p => s.contient(exact(p.la))) ?? Piece { la: arrondi(s.milieu), nom: "Pièce" };
        }
    }

    // --- Ce qu'on lui demande ---

    // Tous les tours, de dedans et de dehors.
    method(Contour[]) contours() { return salles.map(s => s.contour) + salles.map(s => s.trous).flatten() + dehors; }

    method(Salle?) salleEn(v: Vecteur) { return salles.find(s => s.contient(v)); }

    method(int?) murEn(v: Vecteur, marge: double) {
        var trouve: int? = null;
        var loin = LOIN;
        for (let i, m in maison.murs) {
            let d = loinDe(v, exact(m.a), exact(m.b)) - epaisseurs[i] / 2.0;
            if (d <= marge && d < loin) { loin = d; trouve = i; }
        }
        return trouve;
    }

    // La partie de ce mur qui a ses deux faces libres, de son début à sa fin : une fenêtre ne se met pas dans un coin.
    method(Vecteur) libre(mur: int) {
        let m = maison.murs[mur];
        let d = exact(m.b).moins(exact(m.a)).unite();
        var debut = 0.0;
        var fin = m.longueur();
        for (let c in contours()) {
            for (let b in c.bords) {
                if (b.mur != mur) { continue; }
                let t = [b.de.moins(exact(m.a)).scalaire(d), b.vers.moins(exact(m.a)).scalaire(d)];
                debut = max(debut, t.min()!);
                fin = min(fin, t.max()!);
            }
        }
        return Vecteur { x: debut, y: fin };
    }

    // Où se trouve vraiment cette ouverture, de son début à sa fin ; null si le mur est trop court pour elle.
    method(Vecteur?) placeDe(mur: int, o: Ouverture) {
        let l = libre(mur);
        if (l.y - l.x < o.largeur + 4) { return null; }
        let milieu = max(l.x + o.largeur / 2.0 + 2, min(l.y - o.largeur / 2.0 - 2, o.place));
        return Vecteur { x: milieu - o.largeur / 2.0, y: milieu + o.largeur / 2.0 };
    }

    // Les quatre coins de ce que l'on voit de ce mur sur la feuille, entre ces deux distances de son début.
    method(Vecteur[]) tranche(mur: int, de: double, a: double) {
        let m = maison.murs[mur];
        let d = exact(m.b).moins(exact(m.a)).unite();
        let e = d.cote().fois(epaisseurs[mur] / 2.0);
        let p = exact(m.a).plus(d.fois(de));
        let q = exact(m.a).plus(d.fois(a));
        return [p.plus(e), q.plus(e), q.moins(e), p.moins(e)];
    }
}

// Cette forme, coupée en triangles : trois points chacun.
method(Vecteur[]) triangles(forme: Vecteur[]) {
    let reste = forme.copy();
    var aire = 0.0;
    for (let i, v in reste) { aire += v.croix(reste[(i + 1) % reste.length]); }
    if (aire < 0) { reste.reverse(); }
    let tous: Vecteur[] = [];
    while (reste.length > 2) {
        let n = reste.length;
        var coupe = -1;
        var plat = -1;
        for (let i in 0..<n) {
            let a = reste[(i + n - 1) % n]; let b = reste[i]; let c = reste[(i + 1) % n];
            let creux = b.moins(a).croix(c.moins(b));
            if (abs(creux) < 0.000001) { plat = i; break; }                 // trois points alignés : celui du milieu ne sert à rien
            if (creux < 0) { continue; }
            // Une oreille : aucun autre coin n'est dedans.
            let estLibre = !reste.any(v => v != a && v != b && v != c && b.moins(a).croix(v.moins(a)) >= 0 && c.moins(b).croix(v.moins(b)) >= 0 && a.moins(c).croix(v.moins(c)) >= 0);
            if (estLibre) { coupe = i; tous.pushAll([a, b, c]); break; }
        }
        if (coupe < 0 && plat < 0) { break; }                               // une forme qui se croise elle-même
        reste.removeAt(if (coupe >= 0) coupe else plat);
    }
    return tous;
}
