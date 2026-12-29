// Ma maison, jouée au clavier et à la souris par pousse.gp. tests/applications.gp compare la sortie à maison.txt.
import elements;
import maison.app;
import maison.dossier;
import maison.fichier;
import maison.modele;
import maison.plan;
import pousse;

let ENTREE = 13;
let ECHAP = 27;
let EFFACE = 8;
let SUPPR = 127;
let HAUT = 1073741906;
let CTRL = 1073742048;

class Essai {
    let app: App;

    // L'écran des essais est plus petit que la fenêtre : elle y est réduite.
    method(double) reduit(n: double) { return n * app.page.window.realWidth() / app.page.window.width; }
    method avance() { for (let i in 1..3) { app.page.window.show(); app.dessine(); } }
    method souris(x: double, y: double) { pousse_souris(0, reduit(x), reduit(y)); avance(); }
    method clic(x: double, y: double) { souris(x, y); clique(reduit(x), reduit(y)); avance(); }
    method tire(x: double, y: double, u: double, v: double) {
        souris(x, y);
        pousse_bouton(0, 1, true, reduit(x), reduit(y));
        for (let i in 1..4) { souris(x + (u - x) * i / 4, y + (v - y) * i / 4); }
        pousse_bouton(0, 1, false, reduit(u), reduit(v));
        avance();
    }
    method touche(code: int) { frappe(code); avance(); }
    method avecCtrl(code: int) { pousse_touche(0, CTRL, true, false); frappe(code); avance(); pousse_touche(0, CTRL, false, false); avance(); }
    method ecris(texte: string) { pousse_texte(0, texte); avance(); }
    method efface(combien: int) { for (let _ in 1..combien) { touche(EFFACE); } }

    // Les mêmes gestes, à ces endroits du plan, en centimètres.
    method(Vecteur) la(x: double, y: double) { return app.atelier.vue.surEcran(Vecteur { x: x, y: y }); }
    method clicLa(x: double, y: double) { let v = la(x, y); clic(v.x, v.y); }
    method tireLa(x: double, y: double, u: double, v: double) { let a = la(x, y); let b = la(u, v); tire(a.x, a.y, b.x, b.y); }

    method dis(titre: string) {
        let m = app.dossier.maison;
        println("${titre} : ${app.atelier.outil}, ${app.atelier.choix} | ${app.dossier.aDire() ?? ""}");
        println("    ${m.murs.length} murs ; ${app.dossier.plan.salles.map(s => "${s.piece.nom} ${enChiffres(s.surface())}").join(", ")}");
        for (let w in m.murs) { for (let o in w.ouvertures) { println("    ${nomDuGenre(o.genre)} ${o.place} ${o.largeur}${if (o.autreCote) " de l'autre côté" else ""}"); } }
        for (let f in m.meubles) { println("    ${f.sorte} ${f.x} ${f.y} ${f.angle}° ${f.largeur} x ${f.profondeur} ${f.couleur}"); }
    }
}

// Sans carte graphique, ni rien qui la remplace, seule cette partie manque.
method Essai.promene() {
    let v = app.visite ?? { println("3D : absente, ${app.dossier.aDire() ?? ""}"); return; };
    let w = app.page.window;
    println("3D : dans ${app.dossier.plan.salleEn(v.promeneur.place)!.piece.nom}");
    v.promeneur.place = Vecteur { x: -400, y: -100 };
    v.promeneur.cap = 180;
    pousse_touche(0, HAUT, true, false);
    for (let _ in 1..200) { w.show(); app.dessine(); if (v.promeneur.place.x < -462.5) { break; } }
    pousse_touche(0, HAUT, false, false);
    avance();
    println("3D : contre le mur, à ${round(v.promeneur.place.x)} ${round(v.promeneur.place.y)}");
    tire(600, 400, 700, 400);
    println("3D : la tête tournée, de 180° à ${round(v.promeneur.cap)}°");
    clic(140, 32);
    println("3D : d'en haut, ${v.estMaquette}");
    app.photographie();
    for (let _ in 1..1000) { app.dessine(); if (app.photo!.rayons > 0) { break; } }
    println("3D : une photo, ${app.photo!.rayons > 0} ${app.photo!.image.colorAt(640, 360).alpha() == 255}");
    touche(ECHAP);
    touche(ECHAP);
    println("3D : de retour, ${app.visite == null}");
}

method main(args: string[]) {
    let chemin = "${args[0]}/maison.json";
    let w = Window("Essai", 1200, 760);
    let ouvre = () => App(Page(w), Dossier(Fichier { chemin: chemin }, Fichier { chemin: chemin }.relis()), () => date(2026, 6, 21).addMinutes(16 * 60 + 34));
    var app = ouvre();
    var e = Essai { app: app };
    e.avance();
    e.dis("une feuille blanche");

    // Deux pièces côte à côte : le mur entre elles n'est compté qu'une fois.
    e.clic(360, 428);
    e.dis("le bouton de la feuille blanche");
    e.tireLa(-500, -200, 0, 200);
    e.dis("une pièce");
    e.ecris("ignoré");
    e.clic(1100, 130);
    for (let _ in 1..5) { e.touche(EFFACE); }
    e.ecris("Salon");
    e.clic(136, 32);
    e.tireLa(4, -196, 300, 203);
    e.dis("une autre, un peu à côté");

    // Une mesure exacte : elle vaut même si l'on clique aussitôt ailleurs.
    e.clic(970, 216);
    e.efface(4);
    e.ecris("3,5");
    e.clicLa(-250, 0);
    e.dis("3,50 m de large");
    e.clic(970, 216);
    e.efface(4);
    e.ecris("large");
    e.touche(ENTREE);
    e.dis("pas un nombre");

    // Un mur, à la longueur tapée au clavier, puis un autre qui rejoint la maison.
    e.clic(204, 32);
    e.clicLa(0, 200);
    e.souris(e.la(4, 400).x, e.la(4, 400).y);
    e.ecris("2,5");
    e.touche(ENTREE);
    e.clicLa(355, 452);
    e.clicLa(357, 210);
    e.dis("trois murs de plus");
    e.touche(ECHAP);

    // Une porte du côté de la souris, une fenêtre, une baie ; rien ne se pose sur une porte.
    e.clic(272, 32);
    e.clicLa(3, 0);
    e.clicLa(3, 40);
    e.dis("une porte, et pas deux");
    e.clic(356, 32);
    e.clicLa(-250, -200);
    e.clic(1055, 142);
    e.clicLa(-500, 0);
    e.dis("une fenêtre et une baie");

    // Un canapé contre le mur du bas, une table basse, que l'on tourne et que l'on déplace.
    e.clic(448, 32);
    e.clic(980, 170);
    e.clicLa(-250, 150);
    e.clic(980, 280);
    e.clicLa(-251, 32);
    e.touche(ECHAP);
    e.touche(ECHAP);
    e.clicLa(-250, 30);
    e.touche(114);
    e.touche(HAUT);
    e.tireLa(-250, 30, -350, 30);
    e.dis("deux meubles");
    e.avecCtrl(100);
    e.touche(SUPPR);
    e.dis("copié, puis supprimé");

    // Un mur que l'on tire, et la porte avec lui.
    e.tireLa(0, 150, -60, 150);
    e.dis("un mur déplacé");
    e.avecCtrl(122);
    e.dis("Ctrl+Z");
    e.avecCtrl(121);
    e.avecCtrl(122);
    e.touche(ECHAP);

    // Une pièce supprimée emporte ses murs, mais pas ceux des autres.
    e.clicLa(180, 330);
    e.touche(SUPPR);
    e.dis("une pièce de moins");

    // Le soleil, puis la visite : on marche droit devant, sans traverser le mur.
    e.tire(300, 728, 390, 728);
    println("à ${app.minutes / 60} h ${app.minutes % 60}, le soleil est à ${round(app.soleil().hauteur)}°");
    e.clicLa(-100, -100);
    e.clic(1050, 32);
    e.promene();

    // Tout est dans le fichier.
    app.dossier.garde();
    app = ouvre();
    e = Essai { app: app };
    e.avance();
    e.dis("rouverte");
    // Une autre fenêtre la change pendant ce temps.
    writeFile(chemin, readFile(chemin)!.replace("Ma maison", "Ailleurs"));
    sleep(1.1);
    e.avance();
    println("${app.dossier.maison.nom} | ${app.dossier.aDire() ?? ""}");
}
