// Changer les murs : ils se coupent là où ils se croisent, et ne font qu'un quand ils se suivent.
import modele;
import plan;

// Ajoute un mur. Il coupe ceux qu'il croise, et ne double pas ceux qui sont déjà là.
method Maison.ajouteMur(a: Endroit, b: Endroit) {
    if (a == b) { return; }
    murs.push(Mur { a: a, b: b });
    noue();
}

// Remet les murs en ordre après un changement.
method Maison.noue() {
    rapproche();
    for (let _ in 1..2000) { if (!coupeUnMur()) { break; } }
    sansDouble();
    while (recolle()) { }
}

// Deux bouts presque au même endroit sont le même.
private method Maison.rapproche() {
    let bouts: Endroit[] = [];
    let place = (e: Endroit) => {
        if (let b = bouts.find(x => x.loinDe(e) < 2.5)) { return b; }
        bouts.push(e);
        return e;
    };
    for (let i in 0..<murs.length) { murs[i].a = place(murs[i].a); murs[i].b = place(murs[i].b); }
    for (let i in murs.length - 1..0 by -1) { if (murs[i].a == murs[i].b) { murs.removeAt(i); } }
}

// Coupe un mur là où un autre le touche ou le croise. Faux s'il n'y a plus rien à couper.
private method(bool) Maison.coupeUnMur() {
    for (let i in 0..<murs.length) {
        for (let j in 0..<murs.length) {
            if (i == j) { continue; }
            for (let e in [murs[j].a, murs[j].b]) { if (coupe(i, e)) { return true; } }
            if (j < i) { continue; }
            if (let e = croisement(murs[i], murs[j])) {
                let avant = murs.length;
                coupe(i, e);
                coupe(j, e);
                if (murs.length > avant) { return true; }
            }
        }
    }
    return false;
}

// Coupe ce mur en deux à cet endroit, s'il y passe. Ses ouvertures suivent.
private method(bool) Maison.coupe(i: int, e: Endroit) {
    let m = murs[i];
    if (e == m.a || e == m.b || loinDe(exact(e), exact(m.a), exact(m.b)) > 1.5) { return false; }
    let place = m.a.loinDe(e);
    if (place < 2.5 || e.loinDe(m.b) < 2.5) { return false; }
    murs[i] = Mur { a: m.a, b: e, ouvertures: m.ouvertures.filter(o => o.place <= place) };
    let apres = m.ouvertures.filter(o => o.place > place).map(o => o with { place: o.place - round(place) });
    murs.insert(i + 1, Mur { a: e, b: m.b, ouvertures: apres });
    return true;
}

private method(Endroit?) croisement(m: Mur, n: Mur) {
    let p = exact(m.a);
    let d = exact(m.b).moins(p);
    let f = exact(n.b).moins(exact(n.a));
    let croix = d.croix(f);
    if (abs(croix) < 0.001 * d.taille() * f.taille()) { return null; }
    let t = exact(n.a).moins(p).croix(f) / croix;
    let u = exact(n.a).moins(p).croix(d) / croix;
    return if (t > 0 && t < 1 && u > 0 && u < 1) arrondi(p.plus(d.fois(t))) else null;
}

private method Maison.sansDouble() {
    for (let i in murs.length - 1..1 by -1) {
        for (let j in 0..<i) {
            let m = murs[i];
            let estRetourne = murs[j].a == m.b && murs[j].b == m.a;
            if (!estRetourne && !(murs[j].a == m.a && murs[j].b == m.b)) { continue; }
            for (let o in m.ouvertures) { murs[j].ouvertures.push(if (estRetourne) retourne(o, m) else o); }
            murs.removeAt(i);
            break;
        }
    }
}

// La même ouverture, comptée depuis l'autre bout du mur.
private method(Ouverture) retourne(o: Ouverture, m: Mur) {
    return o with { place: round(m.longueur()) - o.place, autreCote: !o.autreCote, autreSens: !o.autreSens };
}

// Deux murs qui se suivent en ligne droite, sans autre mur entre eux, n'en font qu'un.
private method(bool) Maison.recolle() {
    let bouts: int[][Endroit] = [];
    for (let i, m in murs) { for (let e in [m.a, m.b]) { bouts[e] = (bouts[e] ?? []) + [i]; } }
    for (let e, ceux in bouts) {
        if (ceux.length != 2 || ceux[0] == ceux[1]) { continue; }
        let premier = versLa(murs[ceux[0]], e);
        let second = versLa(murs[ceux[1]], e);          // tous deux finissent en e
        if (loinDe(exact(e), exact(premier.a), exact(second.a)) > 0.8 || premier.a == second.a) { continue; }
        let d1 = exact(e).moins(exact(premier.a));
        let d2 = exact(second.a).moins(exact(e));
        if (d1.scalaire(d2) <= 0) { continue; }
        let long = round(premier.longueur());
        let suite = second.ouvertures.map(o => { let r = retourne(o, second); return r with { place: r.place + long }; });
        murs[min(ceux[0], ceux[1])] = Mur { a: premier.a, b: second.a, ouvertures: premier.ouvertures + suite };
        murs.removeAt(max(ceux[0], ceux[1]));
        return true;
    }
    return false;
}

private method(Mur) versLa(m: Mur, e: Endroit) {
    return if (m.b == e) m else Mur { a: m.b, b: m.a, ouvertures: m.ouvertures.map(o => retourne(o, m)) };
}

// Tous les murs qui prolongent celui-ci en ligne droite, lui compris : on les déplace ensemble.
method(int[]) Maison.alignes(mur: int) {
    let trouves = [mur];
    let d = exact(murs[mur].b).moins(exact(murs[mur].a)).unite();
    var k = 0;
    while (k < trouves.length) {
        let m = murs[trouves[k]];
        k++;
        for (let i, n in murs) {
            if (trouves.contains(i) || !(n.a == m.a || n.a == m.b || n.b == m.a || n.b == m.b)) { continue; }
            if (abs(exact(n.b).moins(exact(n.a)).unite().croix(d)) < 0.01) { trouves.push(i); }
        }
    }
    return trouves;
}

// Déplace tous les bouts de mur qui sont là. Les murs qui y arrivent s'allongent ou se raccourcissent ; leurs ouvertures restent où elles sont.
method Maison.deplaceBouts(ceux: Endroit[], dx: int, dy: int) {
    for (let i in 0..<murs.length) {
        let m = murs[i];
        let a = if (ceux.contains(m.a)) m.a.plus(dx, dy) else m.a;
        let b = if (ceux.contains(m.b)) m.b.plus(dx, dy) else m.b;
        if (a == m.a && b == m.b) { continue; }
        // Si seul son début a bougé, une ouverture se compte depuis sa fin.
        let ecart = if (b == m.b) round(a.loinDe(b)) - round(m.longueur()) else 0;
        murs[i] = Mur { a: a, b: b, ouvertures: m.ouvertures.map(o => o with { place: o.place + ecart }) };
    }
}

// Déplace ce mur et ceux qui le prolongent. À petits pas, pour que chaque pièce garde son nom même quand le mur en traverse le milieu.
method Maison.deplaceMur(rang: int, dx: int, dy: int) {
    var ceux = alignes(rang).map(i => [murs[i].a, murs[i].b]).flatten();
    let pas = max(1, (max(abs(dx), abs(dy)) + 19) / 20);
    for (let k in 1..pas) {
        let x = dx * k / pas - dx * (k - 1) / pas;
        let y = dy * k / pas - dy * (k - 1) / pas;
        deplaceBouts(ceux, x, y);
        ceux = ceux.map(e => e.plus(x, y));
        recentre();
    }
    noue();
    recentre();
}

// Ce que l'on a dit d'une pièce se retrouve par un endroit : autant qu'il soit en son milieu.
method Maison.recentre() {
    let p = Plan(this);
    for (let i in 0..<pieces.length) {
        if (let s = p.salleEn(exact(pieces[i].la)) && s.piece == pieces[i]) { pieces[i].la = arrondi(s.milieu); }
    }
}

// Le rang de ce que l'on a dit de cette salle, en l'ajoutant si l'on n'en avait encore rien dit.
method(int) Maison.pieceDe(s: Salle) {
    for (let i, p in pieces) { if (p == s.piece) { return i; } }
    pieces.push(s.piece);
    return pieces.length - 1;
}
