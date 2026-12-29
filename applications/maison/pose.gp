// Où les choses se posent : la souris les mène, le plan les range.
import catalogue;
import dessin;
import modele;
import plan;

// Le bout de mur que l'on désigne : un coin déjà là, un mur, ou l'aplomb d'un autre coin ; sinon, tous les dix centimètres.
// `depuis` est l'autre bout, `estDroit` demande des angles droits, `loin` est ce qui est tout près sur l'écran, en centimètres.
method(Endroit) aimante(p: Plan, v: Vecteur, depuis: Endroit?, estDroit: bool, loin: double, sauf: Endroit[]) {
    let coins = p.maison.murs.map(m => [m.a, m.b]).flatten().filter(e => !sauf.contains(e));
    if (let e = coins.find(e => exact(e).moins(v).taille() < loin)) {
        if (depuis == null || !estDroit || e.x == depuis.x || e.y == depuis.y) { return e; }
    }
    let range = (n: double, autres: int[]) => {
        var mieux = round(n / 10) * 10;
        var ecart = loin * 0.7;
        for (let a in autres) { if (abs(a - n) < ecart) { ecart = abs(a - n); mieux = a; } }
        return mieux;
    };
    var x = range(v.x, coins.map(e => e.x));
    var y = range(v.y, coins.map(e => e.y));
    if (depuis != null && estDroit) { if (abs(v.x - depuis.x) > abs(v.y - depuis.y)) { y = depuis.y; } else { x = depuis.x; } }
    // Sur un mur penché, l'endroit le plus proche de celui-ci.
    if (let i = p.murEn(v, loin * 0.5)) {
        let m = p.maison.murs[i];
        if (!sauf.contains(m.a) && !sauf.contains(m.b) && m.a.x != m.b.x && m.a.y != m.b.y && (depuis == null || !estDroit)) {
            let d = exact(m.b).moins(exact(m.a)).unite();
            return arrondi(exact(m.a).plus(d.fois(v.moins(exact(m.a)).scalaire(d))));
        }
    }
    return Endroit { x: x, y: y };
}

// Ce meuble, à cet endroit : tourné vers la pièce et poussé contre le mur s'il est fait pour cela, collé à ce qu'il touche presque.
method(Meuble) range(p: Plan, m: Meuble, modele: Modele?, v: Vecteur, autres: Meuble[]) {
    var ici = m;
    var place = Vecteur { x: round(v.x / 5) * 5, y: round(v.y / 5) * 5 };
    let salle = p.salleEn(v);
    if (salle != null) {
        let bords = ([salle.contour] + salle.trous).map(c => c.bords).flatten().filter(b => b.vers.moins(b.de).taille() > 20);
        if (modele?.estContreUnMur ?? false) {
            var loin = m.profondeur / 2.0 + 35;
            for (let b in bords) {
                let d = loinDe(v, b.de, b.vers);
                if (d >= loin) { continue; }
                loin = d;
                let mur = b.vers.moins(b.de).unite();
                let vers = mur.cote();                              // du mur vers la pièce
                var t = round(v.moins(b.de).scalaire(mur) / 5) * 5.0;
                let demi = m.largeur / 2.0;
                let long = b.vers.moins(b.de).taille();
                if (t - demi < 12) { t = demi; }                    // dans un coin
                if (long - t - demi < 12) { t = long - demi; }
                ici.angle = (round(atan2(-vers.x, vers.y) * 180 / PI) + 360) % 360;
                place = b.de.plus(mur.fois(t)).plus(vers.fois(m.profondeur / 2.0));
            }
        }
        // Un peu dans un mur, ou presque contre lui : juste à côté.
        for (let b in bords) {
            let mur = b.vers.moins(b.de).unite();
            let vers = mur.cote();
            let t = place.moins(b.de).scalaire(mur);
            if (t < 0 || t > b.vers.moins(b.de).taille()) { continue; }
            let d = place.moins(b.de).scalaire(vers) - emprise(ici, vers);
            if (d > -30 && d < 8) { place = place.moins(vers.fois(d)); }
        }
    }
    // Deux meubles de la même rangée se touchent : une cuisine se pose d'un trait.
    let sens = direction(ici.angle);
    for (let a in autres) {
        if ((a.angle - ici.angle) % 180 != 0) { continue; }
        let ecart = place.moins(Vecteur { x: a.x, y: a.y });
        let x = ecart.scalaire(sens); let y = ecart.scalaire(sens.cote());
        if (abs(y) > (a.profondeur + m.profondeur) / 2.0) { continue; }
        let voulu = (if (x < 0) -1 else 1) * (a.largeur + m.largeur) / 2.0;
        if (abs(x - voulu) < 9) { place = place.plus(sens.fois(voulu - x)); break; }
    }
    ici.x = round(place.x);
    ici.y = round(place.y);
    return ici;
}

// De combien un meuble dépasse son milieu dans cette direction.
private method(double) emprise(m: Meuble, vers: Vecteur) {
    let d = direction(m.angle);
    return abs(d.scalaire(vers)) * m.largeur / 2 + abs(d.cote().scalaire(vers)) * m.profondeur / 2;
}

method(bool) Meuble.couvre(v: Vecteur) {
    let ecart = v.moins(Vecteur { x: x, y: y });
    let d = direction(angle);
    return abs(ecart.scalaire(d)) <= largeur / 2.0 && abs(ecart.scalaire(d.cote())) <= profondeur / 2.0;
}

// Une ouverture dans ce mur, là où est la souris : au milieu si l'on en est tout près. null si elle n'y tient pas, ou si une autre y est déjà.
method(Ouverture?) glisse(p: Plan, mur: int, o: Ouverture, v: Vecteur, sauf: int) {
    let m = p.maison.murs[mur];
    let t = v.moins(exact(m.a)).scalaire(exact(m.b).moins(exact(m.a)).unite());
    let libre = p.libre(mur);
    let centre = (libre.x + libre.y) / 2;
    let voulue = o with { place: if (abs(t - centre) < 8) round(centre) else round(t / 5) * 5 };
    let place = p.placeDe(mur, voulue) ?? return null;
    for (let i, autre in m.ouvertures) {
        if (i == sauf) { continue; }
        if (let a = p.placeDe(mur, autre) && a.x < place.y + 3 && a.y > place.x - 3) { return null; }
    }
    return voulue with { place: round((place.x + place.y) / 2) };
}
