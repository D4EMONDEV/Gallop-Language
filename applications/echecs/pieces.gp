// Les pièces, dessinées ici : aucune image à emporter, et la même allure sur tous les ordinateurs.
//
// Chacune tient dans un carré de 100 sur 100, puis se dessine en deux fois : tout son contour, puis tout son intérieur. Ses morceaux n'en font ainsi qu'un.
import position;

private let TAILLE = 192;                       // de l'image : assez pour un grand écran

private enum Morceau {
    Forme(points: double[]),                    // des coins droits
    Courbe(points: double[]),                   // qui passe par ces points, en s'arrondissant
    Rond(x: double, y: double, rayon: double),
    Barre(x: double, y: double, largeur: double, hauteur: double, rayon: double),
}

private method(Morceau[]) socle() { return [Morceau.Barre(23, 80, 54, 11, 4), Morceau.Barre(29, 73, 42, 9, 3)]; }

private method(Morceau[]) morceaux(s: int) {
    return match (s) {
        PION => socle() + [Morceau.Courbe([42, 45, 58, 45, 60, 60, 68, 76, 32, 76, 40, 60]), Morceau.Barre(36, 42, 28, 7, 3), Morceau.Rond(50, 30, 14)];
        TOUR => socle() + [
            Morceau.Forme([36, 40, 64, 40, 67, 76, 33, 76]),
            Morceau.Forme([28, 16, 38, 16, 38, 23, 45, 23, 45, 16, 55, 16, 55, 23, 62, 23, 62, 16, 72, 16, 72, 33, 65, 41, 35, 41, 28, 33])
        ];
        CAVALIER => [Morceau.Barre(23, 80, 54, 11, 4), Morceau.Courbe([
            31, 80, 33, 68, 42, 57, 45, 50, 38, 51, 30, 57, 23, 58, 20, 51, 24, 44, 31, 33, 35, 24, 35, 13, 43, 19, 55, 19, 67, 28, 74, 43, 75, 62, 73, 80
        ])];
        FOU => socle() + [
            Morceau.Courbe([43, 58, 57, 58, 60, 66, 67, 76, 33, 76, 40, 66]), Morceau.Courbe([50, 15, 60, 27, 65, 41, 59, 54, 50, 56, 41, 54, 35, 41, 40, 27]),
            Morceau.Barre(35, 54, 30, 7, 3), Morceau.Rond(50, 13, 5.5)
        ];
        DAME => socle() + [
            Morceau.Forme([33, 62, 21, 28, 34, 47, 36, 21, 45, 45, 50, 17, 55, 45, 64, 21, 66, 47, 79, 28, 67, 62]), Morceau.Courbe([35, 58, 65, 58, 64, 67, 69, 76, 31, 76, 36, 67]),
            Morceau.Rond(20, 25, 5.5), Morceau.Rond(35, 18, 5.5), Morceau.Rond(50, 14, 5.5), Morceau.Rond(65, 18, 5.5), Morceau.Rond(80, 25, 5.5)
        ];
        else => socle() + [
            Morceau.Barre(47, 6, 6, 24, 1.5), Morceau.Barre(40, 12, 20, 6, 1.5), Morceau.Courbe([50, 25, 58, 31, 57, 44, 43, 44, 42, 31]),
            Morceau.Courbe([49, 46, 40, 34, 26, 32, 19, 43, 23, 56, 33, 68, 33, 77, 67, 77, 67, 68, 77, 56, 81, 43, 74, 32, 60, 34, 51, 46])
        ];
    };
}

// Ce qui se dessine par-dessus, d'un trait.
private method details(c: Canvas, s: int, k: double, trait: Color, clair: Color) {
    let ligne = (x1: double, y1: double, x2: double, y2: double, epaisseur: double) => { c.line(x1 * k, y1 * k, x2 * k, y2 * k, epaisseur * k, trait); };
    match (s) {
        TOUR => { ligne(37, 41, 63, 41, 3); ligne(34, 72, 66, 72, 3); }
        CAVALIER => {
            c.circle(37 * k, 34 * k, 2.8 * k, trait);
            c.circle(25.5 * k, 51 * k, 1.8 * k, trait);
            for (let i in 0..<CRINIERE.length - 2 by 2) { ligne(CRINIERE[i], CRINIERE[i + 1], CRINIERE[i + 2], CRINIERE[i + 3], 2.6); }
        }
        FOU => { ligne(50, 29, 50, 43, 3.4); ligne(43, 36, 57, 36, 3.4); }
        DAME => { ligne(35, 63, 65, 63, 3); ligne(34, 72, 66, 72, 3); }
        ROI => { ligne(34, 69, 66, 69, 3); ligne(50, 48, 50, 62, 3); }
        else => {}
    }
}
private let CRINIERE = [52.0, 26.0, 60.0, 31.0, 65.0, 40.0, 67.0, 52.0, 66.0, 66.0];

// Une courbe fermée qui passe par tous ces points.
private method(double[]) arrondis(points: double[]) {
    let n = points.length / 2;
    let suite: double[] = [];
    for (let i in 0..<n) {
        let px = (r: int) => points[(i + r + n) % n * 2];
        let py = (r: int) => points[(i + r + n) % n * 2 + 1];
        for (let pas in 0..<8) {
            let t = double(pas) / 8.0;
            let ici = (a: double, b: double, c: double, d: double) => 0.5 * (2.0 * b + (c - a) * t + (2.0 * a - 5.0 * b + 4.0 * c - d) * t * t + (3.0 * b - a - 3.0 * c + d) * t * t * t);
            suite.push(ici(px(-1), px(0), px(1), px(2)));
            suite.push(ici(py(-1), py(0), py(1), py(2)));
        }
    }
    return suite;
}

private method dessine(c: Canvas, m: Morceau, k: double, bord: double, couleur: Color) {
    match (m) {
        Forme(points) => plein(c, points, k, bord, couleur);
        Courbe(points) => plein(c, arrondis(points), k, bord, couleur);
        Rond(x, y, rayon) => c.circle(x * k, y * k, (rayon + bord) * k, couleur);
        Barre(x, y, l, h, rayon) => c.roundRect((x - bord) * k, (y - bord) * k, (l + 2 * bord) * k, (h + 2 * bord) * k, (rayon + bord) * k, couleur);
    }
}
private method plein(c: Canvas, points: double[], k: double, bord: double, couleur: Color) {
    let grands = points.map(p => p * k);
    c.polygon(grands, couleur);
    if (bord > 0) { c.polygon(grands, 2 * bord * k, couleur); }
}

// L'image d'une pièce, entourée de vide.
method(Canvas) image(piece: int) {
    let c = Canvas(TAILLE, TAILLE);
    let k = double(TAILLE) / 100.0;
    let estBlanche = camp(piece) == BLANCS;
    let contour = if (estBlanche) rgb(56, 50, 46) else rgb(20, 18, 18);
    let fond = if (estBlanche) rgb(253, 250, 243) else rgb(66, 60, 58);
    let tous = morceaux(sorte(piece));
    for (let m in tous) { dessine(c, m, k, 3.2, contour); }
    for (let m in tous) { dessine(c, m, k, 0, fond); }
    details(c, sorte(piece), k, if (estBlanche) contour else rgb(214, 206, 196), fond);
    return c;
}

// Toutes, rangées par leur nombre.
method(Canvas?[]) lesImages() { return (0..14).map(p => if (sorte(p) >= PION && sorte(p) <= ROI) image(p) else null); }
