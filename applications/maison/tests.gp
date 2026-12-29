// gallop test
import catalogue;
import dossier;
import exemple;
import fichier;
import modele;
import murs;
import plan;
import pose;
import soleil;
import visite;

private method(Endroit) la(x: int, y: int) { return Endroit { x: x, y: y }; }

// Une maison de 6 m sur 4, mesurée au milieu des murs.
private method(Maison) boite() {
    let m = Maison { };
    m.ajouteMur(la(0, 0), la(600, 0));
    m.ajouteMur(la(600, 0), la(600, 400));
    m.ajouteMur(la(600, 400), la(0, 400));
    m.ajouteMur(la(0, 400), la(0, 0));
    return m;
}
private method(string) surfaces(m: Maison) {
    let toutes = Plan(m).salles.map(s => s.surface());
    toutes.sort();
    return toutes.map(s => enChiffres(s)).join(" ");
}

test "quatre murs font une pièce, et leur épaisseur ne compte pas" {
    let p = Plan(boite());
    check(p.salles.length == 1 && p.dehors.length == 1);
    check(p.epaisseurs == [30, 30, 30, 30]);
    check(surfaces(boite()) == "21,09");                    // 5,70 m sur 3,70
    let c = p.salles[0].cotes()!;
    check(enMetres(c.x) == "5,70 m" && enMetres(c.y) == "3,70 m");
    check(arrondi(p.salles[0].milieu) == la(300, 200));
    check(p.salleEn(Vecteur { x: 20, y: 20 }) != null && p.salleEn(Vecteur { x: 10, y: 20 }) == null);
}

test "le sens et l'ordre des murs ne changent rien" {
    let m = Maison { };
    for (let c in [[0, 400, 600, 400], [0, 0, 0, 400], [600, 400, 600, 0], [600, 0, 0, 0]]) { m.ajouteMur(la(c[0], c[1]), la(c[2], c[3])); }
    check(surfaces(m) == "21,09");
}

test "un mur en travers coupe la pièce en deux, et n'a que 10 cm" {
    let m = boite();
    m.ajouteMur(la(200, 0), la(200, 400));
    check(m.murs.length == 7);
    let p = Plan(m);
    check(p.salles.length == 2);
    check(p.epaisseurs.filter(e => e == 10).length == 1);
    check(surfaces(m) == "6,66 14,06");                     // 3,80 x 3,70 et 1,80 x 3,70
}

test "deux murs qui se croisent font quatre pièces" {
    let m = boite();
    m.ajouteMur(la(300, 0), la(300, 400));
    m.ajouteMur(la(0, 200), la(600, 200));
    check(Plan(m).salles.length == 4 && m.murs.length == 12);
}

test "un mur en double ne compte pas, et un mur coupé se recolle" {
    let m = boite();
    m.ajouteMur(la(600, 0), la(0, 0));
    m.ajouteMur(la(100, 0), la(300, 0));
    check(m.murs.length == 4);
    m.ajouteMur(la(300, 0), la(300, 400));
    check(m.murs.length == 7);
    m.murs.removeAt(m.murs.map(x => x.a.x == 300 && x.b.x == 300).indexOf(true)!);
    m.noue();
    check(m.murs.length == 4 && surfaces(m) == "21,09");
}

test "les ouvertures suivent le mur que l'on coupe, retourne ou recolle" {
    var m = boite();
    let haut = m.murs.map(x => x.a.y == 0 && x.b.y == 0).indexOf(true)!;
    m.murs[haut].ouvertures.push(Ouverture { genre: Genre.Porte, place: 100, largeur: 83 });
    m.murs[haut].ouvertures.push(Ouverture { genre: Genre.Fenetre, place: 450, largeur: 120 });
    let ou = () => {
        let tous = m.murs.map(x => x.ouvertures.map(o => exact(x.a).plus(exact(x.b).moins(exact(x.a)).unite().fois(o.place)))).flatten().map(v => round(v.x));
        tous.sort();
        return tous;
    };
    check(ou() == [100, 450]);
    m.ajouteMur(la(300, 0), la(300, 400));
    check(ou() == [100, 450] && m.murs.length == 7);
    m.murs = m.murs.filter(x => !(x.a.x == 300 && x.b.x == 300));
    m.noue();
    check(ou() == [100, 450] && m.murs.length == 4);
}

test "un mur qui ne touche rien, une pièce dans une pièce" {
    let m = boite();
    m.ajouteMur(la(100, 100), la(200, 100));
    var p = Plan(m);
    check(p.salles.length == 1 && p.salles[0].trous.length == 1 && p.dehors.length == 1);
    check(p.epaisseurs.last() == 10);
    check(enChiffres(p.salles[0].surface()) == "20,99");    // moins un mur d'un mètre
    // Un mur qui dépasse dans la pièce lui prend aussi sa place.
    m.ajouteMur(la(100, 0), la(100, 100));
    p = Plan(m);
    check(p.salles.length == 1 && p.salles[0].trous.length == 0);
    // Un pilier fermé, au milieu.
    let n = boite();
    for (let c in [[200, 100, 300, 100], [300, 100, 300, 200], [300, 200, 200, 200], [200, 200, 200, 100]]) { n.ajouteMur(la(c[0], c[1]), la(c[2], c[3])); }
    check(surfaces(n) == "0,81 19,88");
}

test "des murs en biais" {
    let m = Maison { };
    m.ajouteMur(la(0, 0), la(500, 0));
    m.ajouteMur(la(500, 0), la(250, 400));
    m.ajouteMur(la(250, 400), la(0, 0));
    let p = Plan(m);
    check(p.salles.length == 1);
    // L'aire d'un triangle dont chaque côté recule de 15 cm, calculée autrement : par le rayon du cercle qui le touche.
    let tour = 500 + 2 * sqrt(250.0 * 250 + 400 * 400);
    let aire = 500 * 400 / 2.0;
    let rayon = 2 * aire / tour;
    let reste = (rayon - 15) / rayon;
    check(abs(p.salles[0].surface() * 10000 - aire * reste * reste) < 1);
}

test "un mur déplacé entraîne ceux qui le prolongent" {
    let m = boite();
    m.ajouteMur(la(300, 0), la(300, 400));
    let haut = m.murs.map(x => x.a.y == 0 && x.b.y == 0).indexOf(true)!;
    let ceux = m.alignes(haut);
    check(ceux.length == 2);
    m.deplaceBouts(ceux.map(i => [m.murs[i].a, m.murs[i].b]).flatten(), 0, -100);
    m.noue();
    check(m.murs.length == 7 && surfaces(m) == "13,16 13,16");      // 2,80 x 4,70 chacune
}

test "une pièce garde son nom quand un mur la traverse" {
    let m = boite();
    m.ajouteMur(la(300, 0), la(300, 400));
    m.pieces.push(Piece { la: la(150, 200), nom: "Salon" });
    m.pieces.push(Piece { la: la(450, 200), nom: "Chambre" });
    let i = m.murs.map(x => x.a.x == 300 && x.b.x == 300).indexOf(true)!;
    m.deplaceMur(i, -240, 0);
    let noms = Plan(m).salles.map(s => "${s.piece.nom} ${enChiffres(s.surface())}");
    noms.sort();
    check(noms == ["Chambre 19,24", "Salon 1,48"]);
}

test "une ouverture reste entre les coins" {
    let m = boite();
    let p = Plan(m);
    let l = p.libre(0);
    check(l.x == 15 && l.y == 585);
    let o = Ouverture { genre: Genre.Porte, place: 5, largeur: 83 };
    check(p.placeDe(0, o)!.x == 17);
    check(p.placeDe(0, o with { largeur: 580 }) == null);
}

test "le soleil se lève et se couche à l'heure" {
    let proche = (t: DateTime, heure: int, minute: int) => abs(t.hour * 60 + t.minute - heure * 60 - minute) <= 4;
    let paris = villeDe("Paris");
    let ete = leverEtCoucher(paris, date(2026, 6, 21));
    check(proche(ete[0], 5, 47) && proche(ete[1], 21, 58));
    let hiver = leverEtCoucher(paris, date(2026, 12, 21));
    check(proche(hiver[0], 8, 41) && proche(hiver[1], 16, 56));
    // À midi au soleil, il est au sud, au plus haut.
    let midi = soleilDe(paris, date(2026, 6, 21).addMinutes(13 * 60 + 52));
    check(abs(midi.hauteur - 64.6) < 0.3 && abs(midi.cap - 180) < 1);
    check(abs(soleilDe(paris, date(2026, 12, 21).addMinutes(12 * 60 + 49)).hauteur - 17.7) < 0.3);
    // Le soir, à l'ouest.
    check(soleilDe(paris, date(2026, 6, 21).addHours(21)).cap > 270);
    check(villeDe("Atlantide").nom == "Paris");
}

test "une forme se coupe en triangles, sans rien perdre" {
    let aire = (t: Vecteur[]) => (0..<t.length by 3).toArray().map(i => abs(t[i + 1].moins(t[i]).croix(t[i + 2].moins(t[i]))) / 2).sum();
    let v = (x: double, y: double) => Vecteur { x: x, y: y };
    let angle = [v(0, 0), v(4, 0), v(4, 1), v(1, 1), v(1, 3), v(0, 3)];
    check(aire(triangles(angle)) == 6 && triangles(angle).length == 12);
    angle.reverse();
    check(aire(triangles(angle)) == 6);
    check(aire(triangles([v(0, 0), v(2, 0), v(4, 0), v(4, 4), v(0, 4)])) == 16);
    for (let s in Plan(boite()).salles) { check(abs(aire(triangles(s.contour.points())) - s.contour.aire) < 0.01); }
}

// --- À la souris ---

private method(Vecteur) v(x: double, y: double) { return Vecteur { x: x, y: y }; }

test "la souris s'aimante aux coins, aux aplombs et au quadrillage" {
    let p = Plan(boite());
    check(aimante(p, v(596, 6), null, true, 10, []) == la(600, 0));
    check(aimante(p, v(203, 148), null, true, 10, []) == la(200, 150));
    check(aimante(p, v(203, 396), null, true, 10, []) == la(200, 400));             // l'aplomb d'un coin l'emporte sur le quadrillage
    // Tout droit depuis l'autre bout, ou non.
    check(aimante(p, v(330, 230), la(100, 200), true, 10, []) == la(330, 200));
    check(aimante(p, v(330, 230), la(100, 200), false, 10, []) == la(330, 230));
    check(aimante(p, v(596, 6), null, true, 10, [la(600, 0)]) == la(600, 0));       // les autres coins le retiennent encore
}

test "un meuble se tourne vers la pièce et se pousse contre le mur" {
    let p = Plan(boite());
    let boutique = Magasin { };
    let pose = (sorte: string, x: double, y: double, autres: Meuble[]) => {
        let c = boutique.modele(sorte)!;
        let m = range(p, Meuble { sorte: sorte, x: 0, y: 0, largeur: c.largeur, profondeur: c.profondeur, hauteur: c.hauteur }, c, v(x, y), autres);
        return "${m.x} ${m.y} ${m.angle}";
    };
    // Un canapé de 200 x 90, dans une pièce qui va de 15 à 585 et de 15 à 385.
    check(pose("Canapé", 300, 70, []) == "300 60 0");
    check(pose("Canapé", 300, 330, []) == "300 340 180");
    check(pose("Canapé", 60, 200, []) == "60 200 270");
    check(pose("Canapé", 540, 200, []) == "540 200 90");
    check(pose("Canapé", 120, 70, []) == "115 60 0");                   // dans le coin
    check(pose("Canapé", 300, 200, []) == "300 200 0");                 // loin des murs, il reste où il est
    check(pose("Table basse", 60, 200, []) == "70 200 0");              // elle ne se tourne pas, mais n'entre pas dans le mur
    check(pose("Table basse", 900, 200, []) == "900 200 0");            // dehors
    // Deux meubles de cuisine se touchent.
    let evier = Meuble { sorte: "Évier", x: 300, y: 45, largeur: 80, profondeur: 60, hauteur: 90 };
    check(pose("Cuisinière", 376, 50, [evier]) == "370 45 0" && pose("Cuisinière", 224, 50, [evier]) == "230 45 0");
}

test "une ouverture glisse le long de son mur sans en toucher une autre" {
    let m = boite();
    let o = Ouverture { genre: Genre.Fenetre, place: 0, largeur: 120 };
    check(glisse(Plan(m), 0, o, v(203, 0), -1)!.place == 205);
    check(glisse(Plan(m), 0, o, v(296, 0), -1)!.place == 300);          // le milieu
    check(glisse(Plan(m), 0, o, v(10, 0), -1)!.place == 77);            // au bord
    m.murs[0].ouvertures.push(o with { place: 300 });
    check(glisse(Plan(m), 0, o, v(350, 0), -1) == null);
    check(glisse(Plan(m), 0, o, v(350, 0), 0)!.place == 350);
    check(glisse(Plan(m), 0, o, v(425, 0), -1)!.place == 425);
}

// --- La visite ---

test "on passe par les portes, pas à travers les murs ni les meubles" {
    let m = boite();
    m.ajouteMur(la(300, 0), la(300, 400));
    let i = m.murs.map(x => x.a.x == 300 && x.b.x == 300).indexOf(true)!;
    let marche = (x: double, y: double, cap: double, loin: double) => {
        let p = Promeneur { place: v(x, y), cap: cap };
        p.marche(loin, 0, obstacles(Plan(m), Magasin { }));
        return arrondi(p.place);
    };
    check(marche(150, 200, 0, 1000) == la(273, 200));                   // 295, moins sa carrure
    check(marche(150, 200, 180, 1000) == la(37, 200));
    check(marche(150, 200, 45, 1000) == la(273, 363));                  // il glisse le long du mur, jusqu'au coin
    m.murs[i].ouvertures.push(Ouverture { genre: Genre.Porte, place: 200, largeur: 93 });
    check(marche(150, 200, 0, 1000) == la(563, 200));
    m.murs[i].ouvertures[0].genre = Genre.Fenetre;
    check(marche(150, 200, 0, 1000) == la(273, 200));
    m.meubles.push(Meuble { sorte: "Table", x: 200, y: 200, largeur: 160, profondeur: 90, hauteur: 75 });
    check(marche(60, 200, 0, 1000) == la(98, 200));
    m.meubles[0].sorte = "Tapis";
    check(marche(60, 200, 0, 1000) == la(273, 200));
}

test "la visite commence dans la pièce demandée, hors des meubles" {
    let m = maisonDExemple();
    let p = Plan(m);
    let murs = obstacles(p, Magasin { });
    for (let s in p.salles) {
        let ici = promeneurDans(s, murs, m.meubles);
        let avant = ici.place;
        ici.marche(0, 0, murs);
        check(s.contient(avant) && ici.place.moins(avant).taille() < 0.01);
    }
}

// --- Annuler, garder ---

test "annuler et refaire" {
    let d = Dossier(Fichier { chemin: null }, boite());
    d.change("Nom", "nom", () => { d.maison.nom = "A"; });
    d.change("Nom", "nom", () => { d.maison.nom = "AB"; });                // la suite du même mot
    d.change("Mur", "", () => { d.maison.ajouteMur(la(300, 0), la(300, 400)); });
    d.change("Rien", "", () => { });                                     // rien n'a changé : rien à annuler
    check(d.maison.nom == "AB" && d.plan.salles.length == 2);
    d.annule();
    check(d.maison.nom == "AB" && d.plan.salles.length == 1);
    d.annule();
    check(d.maison.nom == "Ma maison");
    d.annule();
    check(d.aDire()! == "Rien à annuler" && d.maison.nom == "Ma maison");
    d.refais();
    d.refais();
    check(d.maison.nom == "AB" && d.plan.salles.length == 2);
    d.annule();
    d.change("Nom", "", () => { d.maison.nom = "C"; });
    d.refais();
    check(d.aDire()! == "Rien à refaire" && d.maison.nom == "C");
}

test "la maison se garde, et un fichier abîmé n'est jamais perdu" {
    let dossier = createTempFolder()!;
    let chemin = "${dossier}/sous/maison.json";
    let f = Fichier { chemin: chemin };
    check(f.relis() == Maison { });
    let m = maisonDExemple();
    check(f.garde(m) && !f.aChange() && Fichier { chemin: chemin }.relis() == m);
    // Une autre séance : celle d'avant est mise de côté.
    let g = Fichier { chemin: chemin };
    var n = g.relis();
    n.nom = "Une autre";
    check(g.garde(n) && f.aChange() && f.relisAncien()!.nom == m.nom && f.relis().nom == "Une autre");
    writeFile(chemin, "{\"version\": 1, \"murs\": 3}");
    let refus = (texte: string) => { writeFile(chemin, texte); try { f.relis(); return ""; } catch (e: FichierIllisible) { return e.message.replace(chemin, "maison.json"); } };
    check(refus("{").startsWith("maison.json, "));
    check(refus("{\"version\": 2}") == "maison.json vient d'une version plus récente de Ma maison");
    check(f.metsDeCote() && !fileExists(chemin) && fileExists(chemin + ".illisible-1"));
}
