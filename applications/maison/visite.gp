// La maison en 3D : s'y promener, la regarder d'en haut sans son toit, la photographier.
import catalogue;
import dessin;
import modele;
import plan;
import scene;
import soleil;
import volume;

private let YEUX = 165.0;           // la hauteur des yeux, en centimètres
private let CARRURE = 22.0;         // ce que l'on prend de place, de chaque côté
private let RAYONS_VOULUS = 400;    // au-delà, la photo ne change plus

// Ce que l'on ne traverse pas : un rectangle tourné.
private struct Obstacle {
    centre: Vecteur;
    sens: Vecteur;
    longueur: double;               // la moitié
    epaisseur: double;              // de même
    estHaut: bool = true;           // il cache la vue

    // Repousse dehors celui qui s'y trouve.
    method(Vecteur) repousse(v: Vecteur) {
        let ecart = v.moins(centre);
        let x = ecart.scalaire(sens); let y = ecart.scalaire(sens.cote());
        let proche = Vecteur { x: max(-longueur, min(x, longueur)), y: max(-epaisseur, min(y, epaisseur)) };
        let dehors = Vecteur { x: x, y: y }.moins(proche);
        let loin = dehors.taille();
        if (loin >= CARRURE) { return v; }
        var ici = Vecteur { x: x, y: y };
        if (loin > 0.001) { ici = proche.plus(dehors.fois(CARRURE / loin)); }
        else if (longueur - abs(x) < epaisseur - abs(y)) { ici.x = (if (x < 0) -1 else 1) * (longueur + CARRURE); }        // par le côté le plus proche
        else { ici.y = (if (y < 0) -1 else 1) * (epaisseur + CARRURE); }
        return centre.plus(sens.fois(ici.x)).plus(sens.cote().fois(ici.y));
    }
}

method(Obstacle[]) obstacles(p: Plan, magasin: Magasin) {
    let tous: Obstacle[] = [];
    for (let i, m in p.maison.murs) {
        let axe = exact(m.b).moins(exact(m.a)).unite();
        let pose = (de: double, a: double) => {
            if (a - de > 0.5) { tous.push(Obstacle { centre: exact(m.a).plus(axe.fois((de + a) / 2)), sens: axe, longueur: (a - de) / 2, epaisseur: p.epaisseurs[i] / 2.0 }); }
        };
        // On passe par les portes et par les baies.
        let passages = m.ouvertures.filter(o => o.bas() == 0).map(o => p.placeDe(i, o)).filter(v => v != null).map(v => v!);
        passages.sortBy(v => v.x);
        var debut = 0.0;
        for (let v in passages) { pose(debut, v.x); debut = max(debut, v.y); }
        pose(debut, m.longueur());
        for (let o in m.ouvertures) {
            if (!(o.genre is Porte)) { continue; }
            let place = p.placeDe(i, o) ?? continue;
            let b = battant(o, p.tranche(i, place.x, place.y));
            tous.push(Obstacle { centre: b.gond.plus(b.sens.fois(b.largeur / 2)), sens: b.sens, longueur: b.largeur / 2, epaisseur: 2 });
        }
    }
    for (let m in p.maison.meubles) {
        if (magasin.modele(m.sorte)?.estFranchissable ?? true) { continue; }
        tous.push(Obstacle { centre: Vecteur { x: m.x, y: m.y }, sens: direction(m.angle), longueur: m.largeur / 2.0, epaisseur: m.profondeur / 2.0, estHaut: m.hauteur > 125 });
    }
    return tous;
}

// Celui qui se promène.
class Promeneur {
    var place: Vecteur;
    var cap: double;                // en degrés, comme sur le plan : 0 vers la droite, 90 vers le bas
    var leve: double = -4;          // vers le haut ou vers le bas

    // Avance de tant de centimètres, et de tant vers sa droite, sans rien traverser.
    method marche(devant: double, droite: double, murs: Obstacle[]) {
        let d = direction(cap);
        let pas = max(1, ceil(sqrt(devant * devant + droite * droite) / 8));        // à petits pas : aucun mur n'est assez mince pour être sauté
        for (let _ in 1..pas) {
            place = place.plus(d.fois(devant / pas)).plus(d.cote().fois(droite / pas));
            for (let _ in 1..3) { for (let o in murs) { place = o.repousse(place); } }       // plusieurs fois : dans un coin, un mur repousse vers l'autre
        }
    }
    method regarde(dx: double, dy: double) {
        cap += dx;
        cap -= round(cap / 360) * 360;
        leve = max(-80, min(leve - dy, 80));
    }
}

// Où commencer : là d'où l'on voit le mieux cette salle et ses meubles.
method(Promeneur) promeneurDans(s: Salle?, murs: Obstacle[], meubles: Meuble[]) {
    let depart = s ?? return Promeneur { place: Vecteur { x: 0, y: 600 }, cap: -90 };
    var mieux = Promeneur { place: depart.milieu, cap: 0 };
    mieux.marche(0, 0, murs);
    let p = depart.contour.points();
    let g = p.map(v => v.x).min()!; let d = p.map(v => v.x).max()!;
    let h = p.map(v => v.y).min()!; let b = p.map(v => v.y).max()!;
    let genants = murs.filter(o => o.estHaut);
    var note = -1.0;
    for (let x in int(g) + 30..int(d) - 30 by 35) {
        for (let y in int(h) + 30..int(b) - 30 by 35) {
            let ici = Vecteur { x: x, y: y };
            if (!depart.contient(ici) || murs.any(o => o.repousse(ici) != ici)) { continue; }
            for (let cap in 0..<360 by 15) {
                // Ce que l'on voit d'ici, dans cinq directions.
                var libre = 0.0;
                for (let cote in [-28, -14, 0, 14, 28]) {
                    let sens = direction(cap + cote);
                    libre += min(min(vueLibre(ici, sens, genants), depart.contour.jusquAuBord(ici, sens)), 700);
                }
                let devant = direction(cap);
                let vus = meubles.filter(m => { let v = Vecteur { x: m.x, y: m.y }.moins(ici); return depart.contient(ici.plus(v)) && v.taille() > 130 && v.unite().scalaire(devant) > 0.88; }).length;
                let vaut = libre / 500 + vus * 0.7;
                if (vaut > note) { note = vaut; mieux = Promeneur { place: ici, cap: cap }; }
            }
        }
    }
    return mieux;
}

// Jusqu'où l'on voit dans cette direction.
private method(double) vueLibre(ici: Vecteur, sens: Vecteur, genants: Obstacle[]) {
    var loin = 2000.0;
    for (let o in genants) {
        // Entre où et où ce rayon est dans ce rectangle, d'un axe puis de l'autre.
        let ecart = ici.moins(o.centre);
        var entre = 0.0; var sort = loin;
        for (let k in 0..1) {
            let axe = if (k == 0) o.sens else o.sens.cote();
            let demi = if (k == 0) o.longueur else o.epaisseur;
            let x = ecart.scalaire(axe); let pas = sens.scalaire(axe);
            if (abs(pas) < 0.000001) { if (abs(x) > demi) { sort = -1; } continue; }
            let a = (-demi - x) / pas; let b = (demi - x) / pas;
            entre = max(entre, min(a, b));
            sort = min(sort, max(a, b));
        }
        if (entre < sort) { loin = entre; }
    }
    return loin;
}

class Visite {
    let plan: Plan;
    let volume: Volume;
    let promeneur: Promeneur;
    let ville: Ville;
    private let images: Images;
    private let murs: Obstacle[];
    var estMaquette: bool = false;
    private var tour: double = 215;         // autour de la maquette
    private var pente: double = 42;
    private var distance: double;
    private let centre: Vecteur;

    constructor(plan: Plan, magasin: Magasin, images: Images, depuis: Salle?) {
        this.plan = plan;
        this.images = images;
        volume = Volume(plan, magasin, images);
        ville = villeDe(plan.maison.ville);
        murs = obstacles(plan, magasin);
        var salle = depuis;
        if (salle == null) { for (let s in plan.salles) { if (salle == null || s.surface() > salle.surface()) { salle = s; } } }
        promeneur = promeneurDans(salle, murs, plan.maison.meubles);
        let bouts = plan.maison.murs.map(m => [exact(m.a), exact(m.b)]).flatten();
        let g = bouts.map(v => v.x).min() ?? 0; let d = bouts.map(v => v.x).max() ?? 0;
        let h = bouts.map(v => v.y).min() ?? 0; let b = bouts.map(v => v.y).max() ?? 0;
        centre = Vecteur { x: (g + d) / 2, y: (h + b) / 2 };
        distance = max(6, sqrt((d - g) * (d - g) + (b - h) * (b - h)) / 100 * 1.25);
    }

    // Ce que font le clavier et la souris pendant ce temps. Vrai si quelque chose bouge encore.
    method(bool) avance(w: Window, temps: double, dx: int, dy: int) {
        if (estMaquette) {
            tour += dx * 0.35;
            pente = max(8, min(pente + dy * 0.3, 88));
            distance = max(3, min(distance * pow(0.9, w.wheel), 80));
            return false;
        }
        promeneur.regarde(-dx * 0.22, -dy * 0.22);
        let appuie = (touches: Key[]) => touches.any(t => w.isDown(t));
        let axe = (plus: Key[], moins: Key[]) => (if (appuie(plus)) 1.0 else 0.0) - (if (appuie(moins)) 1.0 else 0.0);
        let devant = axe([Key.Up, Key.Z, Key.W], [Key.Down, Key.S]);
        let droite = axe([Key.D], [Key.Q, Key.A]);
        let tourne = axe([Key.Right], [Key.Left]);
        let vite = (if (w.isDown(Key.Shift)) 380.0 else 170.0) * temps / max(1, sqrt(devant * devant + droite * droite));
        promeneur.regarde(tourne * 95 * temps, 0);
        if (devant != 0 || droite != 0) { promeneur.marche(devant * vite, droite * vite, murs); }
        return devant != 0 || droite != 0 || tourne != 0;
    }

    // D'où l'on regarde : s'il n'a pas changé, l'image non plus.
    method(string) vue() { return if (estMaquette) "${tour} ${pente} ${distance}" else "${promeneur.place} ${promeneur.cap} ${promeneur.leve}"; }

    private method cadre(s: Scene) {
        if (estMaquette) {
            let a = tour * PI / 180; let b = pente * PI / 180;
            s.viewAngle = 40;
            s.camera(centre.x / 100 + sin(a) * cos(b) * distance, 0.8 + sin(b) * distance, centre.y / 100 + cos(a) * cos(b) * distance, centre.x / 100, 0.8, centre.y / 100);
            return;
        }
        let d = direction(promeneur.cap);
        let b = promeneur.leve * PI / 180;
        let x = promeneur.place.x / 100; let y = YEUX / 100; let z = promeneur.place.y / 100;
        s.viewAngle = 62;
        s.camera(x, y, z, x + d.x * cos(b) * 4, y + sin(b) * 4, z + d.y * cos(b) * 4);
    }

    // Une image tout de suite.
    method dessine(s: Scene, t: DateTime) {
        let soleil = soleilDe(ville, t);
        let soir = obscurite(soleil);
        cadre(s);
        s.ambient = if (estMaquette) 0.4 else 0.3;
        entoure(s, images, plan.maison, soleil);
        volume.dessine(s, !estMaquette, soir, false);
        s.draw();
    }

    // Suit des rayons pendant ce temps, et donne leur nombre.
    method(int) photographie(s: Scene, t: DateTime, secondes: double) {
        let soleil = soleilDe(ville, t);
        cadre(s);
        s.ambient = 0.25;
        entoure(s, images, plan.maison, soleil);
        volume.dessine(s, !estMaquette, obscurite(soleil), true);
        return s.traceFor(secondes);
    }
}

// Une photo qui se précise peu à peu.
class Photo {
    let image: Canvas;
    private let scene: Scene;
    private let visite: Visite;
    private let moment: DateTime;
    var rayons: int = 0;
    private let debut: double;

    constructor(visite: Visite, moment: DateTime, largeur: int, hauteur: int) {
        this.visite = visite;
        this.moment = moment;
        image = Canvas(largeur, hauteur);
        scene = Scene(image);
        debut = clock();
        scene.exposure = clarte();
    }

    // Combien de lumière laisser entrer, comme un appareil photo : une petite image d'essai le dit.
    private method(double) clarte() {
        let essai = Canvas(96, 54);
        let s = Scene(essai);
        while (visite.photographie(s, moment, 0.1) < 24) { }
        let clartes = essai.pixels().map(p => {
            let part = (rang: int) => pow((p >> rang & 0xFF) / 255.0, 2.2);
            return 0.2126 * part(16) + 0.7152 * part(8) + 0.0722 * part(0);
        });
        clartes.sort();
        // Ce qui est au milieu devient un gris moyen ; une fenêtre peut alors éblouir, comme sur une vraie photo.
        let milieu = clartes[clartes.length / 2];
        return max(1, min(0.42 / max(milieu, 0.003), 60));
    }

    method(bool) estFinie() { return rayons >= RAYONS_VOULUS; }
    // La fait avancer pendant ce temps : la fenêtre répond toujours.
    method avance(secondes: double) { if (!estFinie()) { rayons = visite.photographie(scene, moment, secondes); } }
    // En secondes, pour une belle image de cent rayons.
    method(double) reste() { return if (rayons < 2) 0 else max(0, 100 - rayons) * (clock() - debut) / rayons; }
}
