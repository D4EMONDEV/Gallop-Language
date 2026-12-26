// Mes photos, joué au clavier et à la souris par pousse.gp. tests/applications.gp compare la sortie à photos.txt.
import elements;
import paths;
import photos.app;
import photos.boites;
import photos.doublons;
import photos.exemple;
import photos.lecture;
import photos.photo;
import photos.reglages;
import photos.travail;
import pousse;

let ENTREE = 13;
let ECHAP = 27;
let DROITE = 1073741903;
let GAUCHE = 1073741904;
let BAS = 1073741905;
let HAUT_ = 1073741906;
let FIN = 1073741901;
let CTRL = 1073742048;

class Essai {
    let app: App;
    let dossier: string;

    // Montre ce que l'utilisateur vient de faire, et attend que les tâches aient fini.
    method avance() {
        for (let i in 1..3) { app.page.window.show(); app.dessine(); }
        let debut = clock();
        while (app.travaille() && clock() - debut < 60) { app.page.window.show(); app.dessine(); }
        for (let i in 1..2) { app.page.window.show(); app.dessine(); }
    }
    method touche(code: int) { frappe(code); avance(); }
    method avecCtrl(code: int) { pousse_touche(0, CTRL, true, false); frappe(code); avance(); pousse_touche(0, CTRL, false, false); avance(); }
    method clic(x: double, y: double) { pousse_souris(0, x, y); avance(); clique(x, y); avance(); }

    method(string) court(chemin: string) { return chemin.replace(dossier, "…"); }

    method dis(titre: string) {
        let r = app.photos.rubrique(app);
        let p = app.photos.photo(app);
        let boite = if (let b = app.boite) match (b) { BoiteRanger => " | ranger"; BoiteCorbeille => " | corbeille"; else => " | ?"; } else "";
        println("${titre} : écran ${app.ecran}, ${r?.titre ?? "rien"} ${r?.photos.length ?? 0}, ${if (p == null) "aucune choisie" else court(p.chemin)}${if (app.photos.estGrande()) " en grand" else ""}, ${app.groupes.length} groupes${boite}");
    }

    // Ce que contient ce dossier, avec le nombre de photos.
    method montre(titre: string) {
        let compte: int[string] = [];
        for (let p in lisTout(dossier).photos) { let d = court(folderOf(p.chemin)); compte[d] = compte.get(d, 0) + 1; }
        let noms = compte.keys();
        noms.sort();
        println("${titre} : ${noms.map(n => "${n} ${compte[n]!}").join(", ")}");
    }
}

method main(args: string[]) {
    let d = dossierDExemple(date(2026, 12, 25, 12, 0, 0));
    let reglages = "${args[0]}/photos.json";
    let e = Essai { app: App { page: Page(Window("Essai", 1000, 700)), fichier: reglages, reglages: Reglages { } }, dossier: fullPath(d)! };
    let app = e.app;
    e.avance();
    e.dis("au début");
    e.clic(500, 350);               // « Ouvrir un dossier » : le faux zenity ne répond rien
    e.dis("renoncer");
    writeFile(getEnv("REPONSE")!, d);
    e.clic(500, 350);
    e.dis("ouvrir");
    e.montre("dossier");
    println("réglages : ${relisReglages(reglages).dossier == d} ${relisReglages(reglages).destination == null}");
    println(app.rubriques.map(r => "${r.titre} ${r.photos.length}").join(", "));

    // D'un mois à l'autre, puis une photo en grand.
    e.clic(100, 137);
    e.dis("décembre");
    e.touche(DROITE);
    e.touche(DROITE);
    e.dis("flèches");
    e.touche(ENTREE);
    e.dis("Entrée");
    e.touche(DROITE);
    e.dis("suivante");
    e.clic(100, 300);
    e.clic(100, 300);
    e.dis("deux clics à gauche");
    e.touche(GAUCHE);
    e.touche(GAUCHE);
    e.dis("pas avant la première");
    e.touche(FIN);
    e.touche(DROITE);
    e.dis("pas après la dernière");
    e.touche(ECHAP);
    e.dis("Échap");
    e.clic(100, 103);
    e.touche(BAS);
    e.touche(BAS);
    e.dis("2026, une rangée plus bas");
    e.touche(HAUT_);
    e.touche(HAUT_);
    e.dis("deux rangées plus haut");

    // Les doublons : en choisir une autre, en garder deux, jeter le reste.
    e.clic(180, 32);
    let g = app.groupes[0];
    println("premier groupe : ${g.photos.map(p => e.court(p.chemin))}, garde ${g.gardee}");      // la seule à avoir deux copies
    e.clic(if (g.gardee == 0) 300 else 100, 250);
    println("en choisir une autre : ${e.court(g.photos[g.gardee].chemin)}");
    e.clic(900, 162);
    println("tout garder : ${g.enTrop().length} ${app.groupes.map(x => x.enTrop()).flatten().length}");
    e.clic(900, 162);
    println("ou non : ${g.enTrop().length} ${app.groupes.map(x => x.enTrop()).flatten().length}");
    e.clic(820, 100);
    e.dis("corbeille ?");
    e.touche(ECHAP);
    e.dis("Échap");
    e.montre("rien n'a bougé");
    let gardees = app.groupes.map(x => x.photos[x.gardee].chemin);
    writeFile(app.groupes[1].enTrop()[0].chemin, "changée entre-temps");
    e.clic(820, 100);
    e.clic(660, 420);
    e.dis("à la corbeille");
    e.montre("après");
    println("toutes les gardées sont là : ${gardees.all(c => fileExists(c))}");

    // Ranger : une copie ailleurs, puis un déplacement sur place, défait par Ctrl+Z.
    e.clic(60, 32);
    e.clic(930, 32);
    e.dis("ranger ?");
    writeFile(getEnv("REPONSE")!, "${args[0]}/Album");
    e.clic(720, 234);
    e.clic(720, 534);
    let album = lisTout("${args[0]}/Album");
    println("album : ${album.photos.length} photos, ${parMois(album.photos).length} rubriques, ${(listFolder("${args[0]}/Album") ?? []).join(" ")}");
    println("réglages : ${relisReglages(reglages).destination?.endsWith("/Album") ?? false}");
    e.montre("l'original");
    writeFile(getEnv("REPONSE")!, d);
    e.clic(930, 32);
    e.clic(720, 234);
    e.clic(240, 432);
    e.clic(720, 534);
    e.dis("déplacées");
    e.montre("dossier");
    e.avecCtrl(122);
    e.montre("Ctrl+Z");
    e.avecCtrl(122);
    e.montre("encore");

    // Un autre dossier : l'ancienne liste disparaît tout de suite.
    createFolder("${args[0]}/vide");
    app.ouvre("${args[0]}/vide");
    println("un autre : ${app.rubriques.length} rubrique");
    e.avance();
    e.dis("vide");

    app.ferme();
    effaceExemple(d);
    println("tout est effacé : ${!folderExists(d)}");
}
