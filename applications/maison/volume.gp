// La maison en trois dimensions. Une fois bâtie, elle se dessine à chaque image ; un mètre y vaut 1, et la hauteur y est « y ».
import catalogue;
import dessin;
import modele;
import plan;
import scene;
import soleil;

private let PLINTHE = 0.07;
private let DALLE = 0.22;               // l'épaisseur du toit
private let OUVERTE = 82.0;             // de combien s'ouvre une porte, en degrés

// Une boîte tournée : une vitre, un cadre, une porte. (x, y) est son milieu sur le plan, et `angle` tourne comme sur le plan.
private struct Boite { x: double; bas: double; y: double; largeur: double; hauteur: double; profondeur: double; angle: double; couleur: Color; matiere: Matiere = Matiere.Mate; }

// Des triangles d'une même couleur, en train de s'assembler.
private class Facettes {
    let points: double[] = [];
    let taches: double[] = [];          // la place de chaque coin sur l'image collée, un mètre par image

    method triangle(a: Vecteur, b: Vecteur, c: Vecteur, hauteur: double) {
        for (let v in [a, b, c]) { points.pushAll([v.x / 100, hauteur, v.y / 100]); taches.pushAll([v.x / 200, v.y / 200]); }
    }
    method plat(forme: Vecteur[], hauteur: double) {
        let t = triangles(forme);
        for (let i in 0..<t.length by 3) { triangle(t[i], t[i + 1], t[i + 2], hauteur); }
    }
    // Un rectangle debout, d'un endroit à l'autre.
    method debout(a: Vecteur, b: Vecteur, bas: double, haut: double) {
        if (haut - bas < 0.001) { return; }
        let coin = (v: Vecteur, h: double) => [v.x / 100, h, v.y / 100];
        for (let c in [coin(a, bas), coin(b, bas), coin(b, haut), coin(a, bas), coin(b, haut), coin(a, haut)]) { points.pushAll(c); }
        let l = b.moins(a).taille() / 200;
        taches.pushAll([0, bas, l, bas, l, haut, 0, bas, l, haut, 0, haut]);
    }
    method(Model?) modele() { return if (points.length == 0) null else makeModel(points, taches); }
}

private class Morceau { let modele: Model; let couleur: Color; let image: Image?; }

// Une porte ouverte : elle part de ses gonds, dans ce sens.
struct Battant { gond: Vecteur; sens: Vecteur; largeur: double; }

// `t` : les quatre coins de son trou, tels que les donne Plan.tranche.
method(Battant) battant(o: Ouverture, t: Vecteur[]) {
    let axe = t[1].moins(t[0]).unite();
    let cote = if (o.autreCote) [t[3], t[2]] else [t[0], t[1]];
    let gond = if (o.autreSens) cote[1].moins(axe.fois(3)) else cote[0].plus(axe.fois(3));
    let versBout = axe.fois(if (o.autreSens) -1 else 1);
    let sort = (if (o.autreCote) t[3].moins(t[0]) else t[0].moins(t[3])).unite();
    let a = OUVERTE * PI / 180;
    return Battant { gond: gond, sens: versBout.fois(cos(a)).plus(sort.fois(sin(a))), largeur: o.largeur - 7.0 };
}

class Volume {
    let plan: Plan;
    private let magasin: Magasin;
    private let maison: Maison;
    private let haut: double;
    private let murs: Morceau[] = [];
    private let plafonds: Morceau[] = [];
    private let toit: Morceau[] = [];
    private let coupes: Morceau[] = [];         // le dessus des murs, quand on a ôté le toit
    private let boites: Boite[] = [];
    private var estPhoto: bool = false;
    private let terrasse: Morceau[] = [];
    let lampes: Vecteur[] = [];                 // au plafond de chaque pièce
    private let lueurs: Vecteur[] = [];         // d'où vient la lumière du jour qui a rebondi : quelques endroits de chaque pièce

    constructor(plan: Plan, magasin: Magasin, images: Images) {
        this.plan = plan;
        this.magasin = magasin;
        maison = plan.maison;
        haut = maison.hauteur / 100.0;
        for (let s in plan.salles) {
            let sol = Facettes { };
            sol.plat(s.contour.points(), 0.002);
            range(murs, sol, Color.White, images.duSol(s.piece.sol));
            let plafond = Facettes { };
            plafond.plat(s.contour.points(), haut);
            range(plafonds, plafond, rgb(246, 246, 244), null);
            let tour = Facettes { };
            let plinthe = Facettes { };
            for (let c in [s.contour] + s.trous) { leve(c, tour); borde(c, plinthe); }
            range(murs, tour, teinte(s.piece.teinte), null);
            range(murs, plinthe, rgb(248, 248, 246), null);
            lampes.push(s.milieu);
            eclaire(s);
        }
        let facade = Facettes { };
        let dalle = Facettes { };
        for (let c in plan.dehors) {
            leve(c, facade);
            let forme = c.points();
            dalle.plat(forme, haut + DALLE);
            dalle.plat(forme, haut + 0.001);
            for (let b in c.bords) { dalle.debout(b.de, b.vers, haut, haut + DALLE); }
        }
        range(murs, facade, rgb(236, 230, 218), images.enduit);
        let autour = Facettes { };
        for (let c in plan.dehors) { autour.plat(c.elargi(160), -0.008); }
        range(terrasse, autour, rgb(196, 190, 180), images.beton);
        range(toit, dalle, rgb(112, 116, 124), null);
        let dessus = Facettes { };
        for (let c in plan.contours()) { for (let b in c.bords) { dessus.plat([b.axeDe, b.de, b.vers, b.axeVers], haut); } }
        range(coupes, dessus, rgb(58, 64, 78), null);
        let tableau = Facettes { };
        let seuil = Facettes { };
        for (let i, m in maison.murs) { for (let o in m.ouvertures) { perce(i, o, tableau, seuil); } }
        range(murs, tableau, rgb(248, 248, 246), null);
        range(murs, seuil, rgb(176, 160, 138), null);
    }

    // Un endroit pour une petite pièce, quatre pour une grande : la lumière y est à peu près égale.
    private method eclaire(s: Salle) {
        if (s.surface() < 8) { lueurs.push(s.milieu); return; }
        let p = s.contour.points();
        let g = p.map(v => v.x).min()!; let d = p.map(v => v.x).max()!;
        let h = p.map(v => v.y).min()!; let b = p.map(v => v.y).max()!;
        for (let i in [0.27, 0.73]) { for (let j in [0.27, 0.73]) {
            let v = Vecteur { x: g + (d - g) * i, y: h + (b - h) * j };
            if (s.contient(v)) { lueurs.push(v); }
        } }
    }

    private method range(ou: Morceau[], f: Facettes, couleur: Color, image: Image?) {
        if (let m = f.modele()) { ou.push(Morceau { modele: m, couleur: couleur, image: image }); }
    }

    // Les ouvertures de cette face, dans l'ordre où on les rencontre : l'endroit où chacune commence, celui où elle finit, et elle-même.
    private method ouvertures(b: Bord, chacune: (Vecteur, Vecteur, Ouverture) => void) {
        if (b.mur < 0) { return; }
        let m = maison.murs[b.mur];
        let axe = exact(m.b).moins(exact(m.a)).unite();
        let sens = b.vers.moins(b.de).unite();
        let vaPareil = sens.scalaire(axe) > 0;
        let debut = b.de.moins(exact(m.a)).scalaire(axe);
        let liste = m.ouvertures.map(o => { let p = plan.placeDe(b.mur, o); return [p?.x ?? 0, p?.y ?? 0]; });
        let ordre = (0..<liste.length).filter(i => liste[i][1] > 0);
        ordre.sortBy(i => if (vaPareil) liste[i][0] else -liste[i][0]);
        for (let i in ordre) {
            let a = b.de.plus(axe.fois(liste[i][0] - debut));
            let c = b.de.plus(axe.fois(liste[i][1] - debut));
            if (vaPareil) { chacune(a, c, m.ouvertures[i]); } else { chacune(c, a, m.ouvertures[i]); }
        }
    }

    // Une face de mur, du sol au plafond, avec ses trous.
    private method leve(c: Contour, f: Facettes) {
        for (let b in c.bords) {
            var ici = b.de;
            ouvertures(b, (debut, fin, o) => {
                f.debout(ici, debut, 0, haut);
                f.debout(debut, fin, 0, min(o.bas() / 100.0, haut));
                f.debout(debut, fin, min(o.haut() / 100.0, haut), haut);
                ici = fin;
            });
            f.debout(ici, b.vers, 0, haut);
        }
    }

    // Une plinthe, qui s'arrête aux portes.
    private method borde(c: Contour, f: Facettes) {
        for (let b in c.bords) {
            let e = b.vers.moins(b.de).unite().cote().fois(1.2);
            let pose = (de: Vecteur, vers: Vecteur) => {
                f.debout(de.plus(e), vers.plus(e), 0, PLINTHE);
                f.plat([de, vers, vers.plus(e), de.plus(e)], PLINTHE);
            };
            var ici = b.de;
            ouvertures(b, (debut, fin, o) => { if (o.bas() == 0) { pose(ici, debut); ici = fin; } });
            pose(ici, b.vers);
        }
    }

    // Le tour d'un trou, et ce qui le ferme.
    private method perce(i: int, o: Ouverture, tableau: Facettes, seuil: Facettes) {
        let place = plan.placeDe(i, o) ?? return;
        let t = plan.tranche(i, place.x, place.y);
        let bas = min(o.bas() / 100.0, haut);
        let sommet = min(o.haut() / 100.0, haut);
        tableau.debout(t[0], t[3], bas, sommet);
        tableau.debout(t[1], t[2], bas, sommet);
        tableau.plat(t, sommet - 0.001);
        (if (bas > 0) tableau else seuil).plat(t, bas + 0.003);
        let m = maison.murs[i];
        let axe = exact(m.b).moins(exact(m.a)).unite();
        let angle = atan2(axe.y, axe.x) * 180 / PI;
        let centre = t[0].plus(t[2]).fois(0.5);
        let l = o.largeur / 100.0;
        if (o.genre is Porte) { porte(o, t, axe, angle, sommet); return; }
        let cadre = if (o.genre is Baie) rgb(70, 76, 86) else rgb(244, 244, 242);
        let pose = (x: double, y: double, largeur: double, hauteur: double) => {
            let v = centre.plus(axe.fois(x * 100));
            boites.push(Boite { x: v.x, bas: y, y: v.y, largeur: largeur, hauteur: hauteur, profondeur: 0.06, angle: angle, couleur: cadre, matiere: Matiere.Polie });
        };
        for (let y in [bas, sommet - 0.05]) { pose(0, y, l, 0.05); }
        for (let x in [-1, 1]) { pose(x * (l / 2 - 0.025), bas + 0.05, 0.05, sommet - bas - 0.1); }
        let vitres = max(1, round(l / 0.9));
        for (let k in 1..<vitres) { pose(-l / 2 + l * k / vitres, bas + 0.05, 0.07, sommet - bas - 0.1); }
        boites.push(Boite { x: centre.x, bas: bas + 0.05, y: centre.y, largeur: l - 0.1, hauteur: sommet - bas - 0.1, profondeur: 0.012, angle: angle, couleur: rgb(238, 246, 248), matiere: Matiere.Verre });
    }

    private method porte(o: Ouverture, t: Vecteur[], axe: Vecteur, angle: double, sommet: double) {
        // Le cadre, de chaque côté du mur.
        let epais = t[0].moins(t[3]).taille() / 100 + 0.03;
        let centre = t[0].plus(t[2]).fois(0.5);
        let blanc = rgb(248, 248, 246);
        for (let x in [-1, 1]) {
            let v = centre.plus(axe.fois(x * (o.largeur / 2.0 - 1.5)));
            boites.push(Boite { x: v.x, bas: 0, y: v.y, largeur: 0.03, hauteur: sommet, profondeur: epais, angle: angle, couleur: blanc });
        }
        boites.push(Boite { x: centre.x, bas: sommet - 0.03, y: centre.y, largeur: o.largeur / 100.0, hauteur: 0.03, profondeur: epais, angle: angle, couleur: blanc });
        // La porte, ouverte.
        let b = battant(o, t);
        let tourne = atan2(b.sens.y, b.sens.x) * 180 / PI;
        let v = b.gond.plus(b.sens.fois(b.largeur / 2));
        boites.push(Boite { x: v.x, bas: 0.006, y: v.y, largeur: b.largeur / 100, hauteur: sommet - 0.04, profondeur: 0.04, angle: tourne, couleur: rgb(238, 236, 230) });
        let poignee = b.gond.plus(b.sens.fois(b.largeur - 10));
        boites.push(Boite { x: poignee.x, bas: 1.02, y: poignee.y, largeur: 0.13, hauteur: 0.02, profondeur: 0.13, angle: tourne, couleur: rgb(190, 194, 200), matiere: Matiere.Metal });
    }

    // --- Dessiner ---

    // Toute la maison, avec son toit ou sans lui. `soir` va de 0, en plein jour, à 1 : les lampes brillent.
    // Pour trace(), `estPhoto` est vrai : la lumière rebondit alors d'elle-même d'un mur à l'autre, ce que quelques lampes imitent sinon.
    method dessine(s: Scene, avecToit: bool, soir: double, estPhoto: bool) {
        this.estPhoto = estPhoto;
        for (let m in murs + terrasse) { pose(s, m); }
        for (let m in (if (avecToit) plafonds + toit else coupes)) { pose(s, m); }
        for (let b in boites) { habille(s.box(b.x / 100, b.bas + b.hauteur / 2, b.y / 100, b.largeur, b.hauteur, b.profondeur, b.couleur).turn(-b.angle), b.matiere, soir); }
        for (let m in maison.meubles) { meuble(s, m, soir); }
        if (avecToit && !estPhoto) { for (let v in lueurs) { s.lamp(v.x / 100, haut * 0.55, v.y / 100, 0.62 * (1 - soir), rgb(255, 238, 212)); } }
        if (soir <= 0) { return; }
        let force = soir * douceur();
        for (let i, v in lampes) {
            let taille = sqrt(plan.salles[i].surface());
            if (avecToit) { s.sphere(v.x / 100, haut - 0.12, v.y / 100, 0.11, rgb(255, 232, 196)).glow(3 * force); }
            s.lamp(v.x / 100, haut - 0.3, v.y / 100, (0.6 + 0.5 * taille) * force, rgb(255, 214, 164));
        }
    }

    private method pose(s: Scene, m: Morceau) {
        let solide = s.model(m.modele, 0, 0, 0);
        solide.color = m.couleur;
        if (let image = m.image) { solide.cover(image); }
    }

    private method meuble(s: Scene, m: Meuble, soir: double) {
        let d = direction(m.angle);
        for (let b in magasin.blocs(m)) {
            let v = Vecteur { x: m.x, y: m.y }.plus(d.fois(b.x)).plus(d.cote().fois(b.z)).fois(0.01);
            let y = (b.bas + b.hauteur / 2) / 100;
            let l = b.largeur / 100; let h = b.hauteur / 100;
            let solide = match (b.forme) {
                Boite => s.box(v.x, y, v.y, l, h, b.profondeur / 100, b.couleur).turn(-m.angle);
                Cylindre => s.cylinder(v.x, y, v.y, l / 2, h, b.couleur);
                Boule => s.sphere(v.x, y, v.y, l / 2, b.couleur);
            };
            habille(solide, b.matiere, soir);
            if (b.matiere is Lumiere && soir > 0) { s.lamp(v.x, y + h / 2 + 0.15, v.y, 0.5 * soir * douceur(), rgb(255, 206, 150)); }
        }
    }

    // Dans une photo, la lumière qui rebondit s'ajoute à celle des lampes : aussi fortes, elles éblouiraient.
    private method(double) douceur() { return if (estPhoto) 0.3 else 1; }

    private method habille(s: Solid, m: Matiere, soir: double) {
        match (m) {
            Mate => {}
            Polie => s.polish(0.35);
            Metal => s.metal(0.3);
            Miroir => s.metal(0);
            Verre => { if (estPhoto) { s.glass(); } else { s.color = rgb(214, 232, 238, 26); } }
            Lumiere => { if (soir > 0) { s.glow(1 + (2.5 * douceur() - 1) * soir); } }
        }
    }
}

// --- Les images collées sur les sols et la façade : deux mètres de côté, faites une seule fois ---

class Images {
    let parquet: Image = imageDuParquet();
    let carrelage: Image = imageDuCarrelage();
    let moquette: Image = grain(rgb(172, 164, 176), 0.16);
    let beton: Image = grain(rgb(178, 178, 176), 0.05);
    let enduit: Image = grain(rgb(255, 255, 255), 0.04);
    let herbe: Image = grain(rgb(126, 142, 96), 0.2);

    method(Image) duSol(s: Sol) { return match (s) { Parquet => parquet; Carrelage => carrelage; Moquette => moquette; Beton => beton; }; }
}

private let COTE = 512;         // des pixels

// Un nombre de 0 à 1, toujours le même pour les mêmes rangs : il a l'air tiré au hasard, sans déranger random().
private method(double) hasard(i: int, j: int) {
    var n = (i * 374761393 + j * 668265263) & 0xFFFFFFFF;
    n = ((n ^ n >> 13) * 1274126177) & 0xFFFFFFFF;
    return ((n ^ n >> 16) & 0xFFFF) / 65536.0;
}

private method(Image) imageDuParquet() {
    let c = Canvas(COTE, COTE);
    let lames = 14;
    let large = double(COTE) / lames;
    for (let i in 0..<lames) {
        let decale = hasard(i, 7) * COTE;
        for (let k in 0..1) {               // deux lames bout à bout, d'un mètre chacune
            let ton = 0.86 + hasard(i, k) * 0.22;
            let y = decale + k * COTE / 2;
            for (let tour in [-COTE, 0]) {
                c.rect(i * large, y + tour, large, COTE / 2, rgb(192, 148, 102).ton(ton));
                for (let veine in 0..5) {
                    let x = i * large + 3 + hasard(i * 9 + k, veine) * (large - 6);
                    c.line(x, y + tour, x + hasard(veine, i + k) * 4 - 2, y + tour + COTE / 2, 1, rgb(110, 74, 44, 34));
                }
                c.rect(i * large, y + tour, large, 1.5, rgb(84, 56, 34, 170));
            }
        }
        c.rect(i * large, 0, 1.5, COTE, rgb(84, 56, 34, 150));
    }
    return c;
}

private method(Image) imageDuCarrelage() {
    let c = Canvas(COTE, COTE);
    c.clear(rgb(168, 170, 172));
    let cote = COTE / 4;
    for (let i in 0..<4) { for (let j in 0..<4) { c.rect(i * cote + 1.5, j * cote + 1.5, cote - 3, cote - 3, rgb(222, 224, 226).ton(0.96 + hasard(i, j) * 0.06)); } }
    return c;
}

// Des taches douces, qui se raccordent d'un bord à l'autre de l'image.
private method(double) nuage(x: int, y: int) {
    let pas = COTE / 16;
    let i = x / pas; let j = y / pas;
    let u = double(x % pas) / pas; let v = double(y % pas) / pas;
    let coin = (a: int, b: int) => hasard((i + a) % 16, (j + b) % 16 + 99);
    return (coin(0, 0) * (1 - u) + coin(1, 0) * u) * (1 - v) + (coin(0, 1) * (1 - u) + coin(1, 1) * u) * v;
}

private method(Image) grain(couleur: Color, force: double) {
    let c = Canvas(COTE, COTE);
    let pixels = (0..<COTE * COTE).map(i => {
        let ton = 1 - force * hasard(i % COTE, i / COTE) - force * nuage(i % COTE, i / COTE);
        return 0xFF << 24 | round(couleur.red() * ton) << 16 | round(couleur.green() * ton) << 8 | round(couleur.blue() * ton);
    });
    c.setPixels(pixels);
    return c;
}

// --- Le monde autour ---

// Le ciel, l'herbe et la lumière du soleil, à cette place dans le ciel.
method entoure(s: Scene, images: Images, maison: Maison, soleil: Soleil) {
    let sens = direction(maison.nord + soleil.cap - 90);        // le nord est en haut de la feuille
    let h = soleil.hauteur * PI / 180;
    s.hasSky = true;
    s.light(sens.x * cos(h), sin(h), sens.y * cos(h));
    s.sunSize = 1.5;
    s.plane(0, -0.02, 0, 500, 500, Color.White).cover(images.herbe, 190, 190);
}

// De 0, en plein jour, à 1, quand il fait assez sombre pour allumer.
method(double) obscurite(soleil: Soleil) { return max(0, min(1, (6 - soleil.hauteur) / 8)); }
