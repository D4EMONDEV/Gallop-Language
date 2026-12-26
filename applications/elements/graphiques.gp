// Des graphiques, sur une fenêtre ou sur n'importe quel dessin.
import elements;

// Dix couleurs que l'on distingue bien. Un rang plus grand recommence au début.
method(Color) teinte(rang: int) {
    return match (rang % 10) {
        0 => rgb(46, 134, 193); 1 => rgb(230, 126, 34); 2 => rgb(39, 155, 96); 3 => rgb(155, 89, 182); 4 => rgb(214, 69, 80);
        5 => rgb(22, 160, 156); 6 => rgb(212, 160, 23); 7 => rgb(127, 96, 72); 8 => rgb(232, 100, 160); else => rgb(105, 117, 134);
    };
}

// Une barre remplie jusqu'à cette part, de 0 à 1.
method Canvas.barre(z: Zone, part: double, couleur: Color) {
    let rayon = z.hauteur / 2;
    roundRect(z.x, z.y, z.largeur, z.hauteur, rayon, rgb(234, 237, 242));
    let remplie = z.largeur * max(0, min(part, 1));
    if (remplie > 0) { roundRect(z.x, z.y, max(remplie, z.hauteur), z.hauteur, rayon, couleur); }
}

// Un anneau partagé selon ces valeurs, à partir du haut et dans le sens d'une montre. Celles qui ne sont pas positives ne comptent pas.
method Canvas.anneau(x: double, y: double, rayon: double, epaisseur: double, valeurs: double[], couleurs: Color[]) {
    let total = valeurs.filter(v => v > 0).sum();
    if (total <= 0) { circle(x, y, rayon, epaisseur, rgb(234, 237, 242)); return; }
    var debut = 0.0;
    for (let i, v in valeurs) {
        if (v <= 0) { continue; }
        let fin = debut + v / total;
        let pas = max(1, ceil((fin - debut) * 90));
        let points: double[] = [];
        for (let k in 0..pas) { ajoute(points, x, y, rayon, debut + (fin - debut) * k / pas); }
        for (let k in pas..0 by -1) { ajoute(points, x, y, rayon - epaisseur, debut + (fin - debut) * k / pas); }
        polygon(points, couleurs[i]);
        debut = fin;
    }
}

private method ajoute(points: double[], x: double, y: double, rayon: double, tour: double) {
    points.push(x + rayon * sin(2 * PI * tour));
    points.push(y - rayon * cos(2 * PI * tour));
}

struct Serie {
    nom: string;
    couleur: Color;
    valeurs: double[];      // une par groupe, jamais négative
}

// Des barres verticales, une par série dans chaque groupe. Donne le rang du groupe sous la souris, ou -1.
method(int) Page.histogramme(z: Zone, groupes: string[], series: Serie[], legende: (double) => string) {
    let plus = series.map(s => s.valeurs.max() ?? 0).max() ?? 0;
    let marche = graduation(plus / 5);
    let marches = max(1, ceil(plus / marche));
    let haut = marche * marches;
    let gauche = z.x + 74;
    let bas = z.bas() - 28;
    let hauteur = bas - z.y - 8;
    for (let k in 0..marches) {
        let y = bas - hauteur * k / marches;
        w.line(gauche, y, z.droite(), y, 1, trait());
        w.ecrisADroite(gauche - 10, y - w.textHeight(13) / 2, legende(marche * k), 13, encrePale());
    }
    let pas = (z.droite() - gauche) / max(1, groupes.length);
    var survolee = -1;
    for (let i, nom in groupes) {
        let place = zone(gauche + i * pas, z.y, pas, z.hauteur);
        if (survole(place)) { survolee = i; w.roundRect(place.x + 2, z.y, pas - 4, z.hauteur, 6, rgb(46, 98, 214, 18)); }
        let largeur = min(26, pas * 0.7 / max(1, series.length));
        for (let k, s in series) {
            let h = hauteur * s.valeurs[i] / haut;
            let x = place.x + pas / 2 + (k - series.length / 2.0) * largeur;
            if (h > 0) { w.roundRect(x + 1, bas - h, largeur - 2, h, min(3, h / 2), s.couleur); }
        }
        w.ecrisAuCentre(zone(place.x, bas, pas, 28), nom, 14, if (survolee == i) encre() else encrePale());
    }
    return survolee;
}

// Le premier nombre rond (1, 2, 2,5 ou 5, puis des zéros) au moins aussi grand que cette valeur.
method(double) graduation(valeur: double) {
    if (valeur <= 0) { return 1; }
    let puissance = pow(10.0, floor(log10(valeur)));
    for (let m in [1.0, 2.0, 2.5, 5.0]) { if (valeur <= m * puissance) { return m * puissance; } }
    return 10 * puissance;
}

test "une graduation est un nombre rond assez grand" {
    check([0.0, 1.0, 1.2, 3.0, 26.0, 99.0, 1000.0, 1001.0].map(v => graduation(v)) == [1.0, 1.0, 2.0, 5.0, 50.0, 100.0, 1000.0, 2000.0]);
}

test "un anneau montre ses parts dans l'ordre" {
    let c = Canvas(100, 100);
    c.anneau(50, 50, 50, 20, [1.0, 0.0, 1.0], [Color.Red, Color.Green, Color.Blue]);
    check(c.colorAt(90, 50) == rgb(230, 41, 55));       // à droite, la première
    check(c.colorAt(10, 50) == rgb(0, 110, 230));       // à gauche, la dernière
    check(c.colorAt(50, 50) == rgb(0, 0, 0, 0));        // le milieu reste vide
}
