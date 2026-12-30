// Mes échecs, joué au clavier et à la souris par pousse.gp. tests/applications.gp compare la sortie à echecs.txt.
import documents;
import echecs.app;
import echecs.exemple;
import echecs.fichier;
import echecs.notation;
import echecs.partie;
import echecs.position;
import elements;
import pousse;

let GAUCHE = 1073741904;
let DROITE = 1073741903;
let DEBUT = 1073741898;
let FIN = 1073741901;
let ECHAP = 27;
let CTRL = 1073742048;

class Essai {
    let app: App;

    method avance() { for (let i in 1..3) { app.page.window.show(); app.dessine(); } }
    method touche(code: int) { frappe(code); avance(); }
    method avecCtrl(code: int) {
        pousse_touche(0, CTRL, true, false);
        frappe(code);
        avance();
        pousse_touche(0, CTRL, false, false);
        avance();
    }
    method clic(x: double, y: double) { pousse_souris(0, x, y); avance(); clique(x, y); avance(); }
    method(double[]) milieu(nom: string) { let z = app.zone(placeNommee(nom)!); return [z.x + z.width / 2, z.y + z.height / 2]; }
    method case(nom: string) { let m = milieu(nom); clic(m[0], m[1]); }
    method tire(de: string, vers: string) {
        let a = milieu(de);
        let b = milieu(vers);
        pousse_souris(0, a[0], a[1]);
        avance();
        pousse_bouton(0, 1, true, a[0], a[1]);
        avance();
        pousse_souris(0, b[0], b[1]);
        avance();
        pousse_bouton(0, 1, false, b[0], b[1]);
        avance();
    }

    // Attend que l'ordinateur ait fini.
    method laisseLeReflechir() {
        let limite = clock() + 30;
        app.dessine();
        while (app.reflechitIl() && clock() < limite) { app.page.window.show(); app.dessine(); }
        avance();
    }

    method dis(titre: string) {
        let p = app.partie;
        let fin = p.fin();
        println("${titre} : [${p.noms.join(" ")}] ${if (p.position.trait == BLANCS) "aux Blancs" else "aux Noirs"}, ${resultat(fin)}${if (fin == null) "" else " ${pourquoi(fin)}"}"
            + "${if (let v = app.vue) ", vue ${v}" else ""}${if (app.choisie >= 0) ", ${nomDeLaPlace(app.choisie)} choisie" else ""}${if (app.enBas == NOIRS) ", Noirs en bas" else ""}");
    }
}

method main(args: string[]) {
    let chemin = "${args[0]}/partie.json";
    let app = App(Page(Window("Essai", int(LARGEUR), int(HAUTEUR))), Document<PartieGardee> { path: chemin }, null);
    let e = Essai { app: app };
    let garde = () => { let g = fromJson<PartieGardee>(readFile(chemin)!); println("    gardé : ${g.coups.join(" ")}, ordinateur ${g.ordinateur ?? "aucun"}, niveau ${g.niveau}, en bas ${g.enBas}, abandon ${g.abandon ?? "aucun"}"); };
    app.ouvre(PartieGardee { ordinateur: null });
    e.avance();
    e.dis("au début");

    // Deux clics, ou la souris tenue.
    e.case("e2");
    e.dis("un clic");
    e.case("e5");
    e.dis("trop loin");
    e.case("e2");
    e.case("e4");
    e.dis("deux clics");
    e.tire("e7", "e5");
    e.dis("tiré");
    e.tire("g1", "g3");
    e.dis("tiré où il ne va pas");
    e.case("d8");
    e.dis("la pièce de l'autre");
    e.case("g1");
    e.case("g1");
    e.dis("lâchée par un second clic");
    e.case("g1");
    e.case("b1");
    e.dis("une autre pièce");
    e.case("c3");
    garde();

    // Revoir, reprendre, retourner.
    e.touche(GAUCHE);
    e.touche(GAUCHE);
    e.dis("deux fois en arrière");
    e.case("d7");
    e.dis("on ne joue pas dans le passé");
    e.touche(DEBUT);
    e.touche(DROITE);
    e.dis("au début, puis un coup");
    e.touche(FIN);
    e.avecCtrl(122);
    e.dis("Ctrl+Z");
    e.touche(102);
    e.case("g1");
    e.case("f3");
    e.dis("retourné");
    e.clic(840, 290);
    e.dis("clic dans la liste, sous les coups");
    e.clic(780, 126);
    e.dis("clic sur le premier coup");
    e.clic(940, 126);
    e.dis("sur le deuxième");
    e.touche(FIN);

    // Une promotion : quatre pièces au choix.
    app.ouvre(PartieGardee { depart: "8/P5k1/8/8/8/8/6K1/8 w - - 0 1", ordinateur: null });
    e.avance();
    e.tire("a7", "a8");
    println("à choisir : ${app.promotion.map(c => enCases(c)).join(" ")}");
    e.case("h1");
    println("à côté, il renonce : ${app.promotion.length}");
    e.case("a7");
    e.case("a8");
    e.case("a5");
    e.dis("un cavalier");

    // Contre l'ordinateur : il n'a qu'un coup possible, puis il est mat.
    let opera = lisLePgn(A_L_OPERA);
    app.ouvre(PartieGardee { coups: opera.coups.map(c => enCases(c)), ordinateur: "noirs", niveau: 4 });
    e.avance();
    e.case("b3");
    e.case("b8");
    e.laisseLeReflechir();
    println("il a répondu ${app.partie.noms.last()}");
    e.case("d1");
    e.case("d8");
    println("${app.partie.noms.last()} : ${resultat(app.partie.fin())}, ${pourquoi(app.partie.fin()!)}");
    e.clic(806, 486);
    println("reprendre : ${app.partie.noms.slice(-3 + app.partie.noms.length, app.partie.noms.length).join(" ")}");
    e.touche(99);
    e.laisseLeReflechir();
    println("conseil : ${if (app.conseil == 0) "aucun" else enCases(app.conseil)}");
    e.touche(ECHAP);
    println("Échap : ${app.conseil}");

    // Une nouvelle partie, avec les Noirs, contre un débutant : il commence.
    e.touche(110);
    println("nouvelle : ${app.nouvelle != null}");
    e.clic(420, 324);
    e.clic(330, 401);
    println("choisi : couleur ${app.nouvelle!.couleur}, niveau ${app.nouvelle!.niveau}");
    e.clic(690, 547);
    e.laisseLeReflechir();
    println("il a joué ${app.partie.coups.length} coup, ${if (app.enBas == NOIRS) "les Noirs sont en bas" else "?"}, nouvelle ${app.nouvelle != null}");
    e.clic(940, 528);
    println("abandon : ${resultat(app.partie.fin())}, ${pourquoi(app.partie.fin()!)}");
    println("    gardé : ${fromJson<PartieGardee>(readFile(chemin)!).abandon ?? "rien"}");
    e.touche(110);
    e.touche(ECHAP);
    println("annulée : ${resultat(app.partie.fin())}");

    // Enregistrer, puis rouvrir.
    let pgn = "${args[0]}/partie.pgn";
    app.ouvre(PartieGardee { coups: opera.coups.map(c => enCases(c)), ordinateur: null });
    writeFile(getEnv("REPONSE")!, pgn);
    e.clic(940, 570);
    println(readFile(pgn)!.split('\n').filter(l => !l.startsWith("[Date")).join("\n").trim());
    app.ouvre(PartieGardee { });
    e.clic(806, 570);
    println("rouverte : ${app.partie.coups == opera.coups}, vue ${app.vue ?? -1}");
    writeFile(pgn, "1. e4 e5 2. Nf6");
    e.clic(806, 570);
    println("abîmée, elle reste : ${app.partie.coups == opera.coups}");
    writeFile(getEnv("REPONSE")!, "");
}
