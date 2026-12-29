// Mon budget, joué au clavier et à la souris par pousse.gp. tests/applications.gp compare la sortie à budget.txt.
import documents;
import budget.app;
import budget.dates;
import budget.exemple;
import budget.fichier;
import budget.formulaire;
import budget.modele;
import elements;
import french;
import pousse;

let ENTREE = 13;
let ECHAP = 27;
let TAB = 9;
let EFFACE = 8;
let SUPPR = 127;
let DROITE = 1073741903;
let GAUCHE = 1073741904;
let BAS = 1073741905;
let FIN = 1073741901;
let CTRL = 1073742048;

class Essai {
    let app: App;

    // Montre ce que l'utilisateur vient de faire : une image pour le lire, deux pour le dessiner.
    method avance() { for (let i in 1..3) { app.page.window.show(); app.dessine(); } }
    method touche(code: int) { frappe(code); avance(); }
    method avecCtrl(code: int) {
        pousse_touche(0, CTRL, true, false);
        frappe(code);
        avance();
        pousse_touche(0, CTRL, false, false);
        avance();
    }
    method ecris(texte: string) { pousse_texte(0, texte); avance(); }
    method clic(x: double, y: double) { pousse_souris(0, x, y); avance(); clique(x, y); avance(); }
    method doubleClic(x: double, y: double) {
        for (let i in 1..5) { if (app.formulaire == null) { clic(x, y); clique(x, y); avance(); } }     // un ordinateur chargé peut le manquer
    }

    method dis(titre: string) {
        let f = app.formulaire;
        let boite = if (f == null) "" else " | ${if (f.estRevenu) "revenu" else "dépense"} ${f.jour} [${f.montant}] [${f.libelle}] [${f.categorie}]${if (f.chaqueMois) " ↻" else ""} ${f.probleme()}";
        println("${titre} : écran ${app.ecran}, ${app.mois.nomDuMois()}, ${app.budget.operations.length} opérations, reste ${euros(app.budget.solde(app.mois))}${boite}");
    }
}

method dernieres(b: Budget, n: int) {
    for (let o in b.operations.slice(max(0, b.operations.length - n), b.operations.length)) {
        println("    ${o.jour.shortDate()} ${o.libelle} | ${o.categorie} | ${amount(o.centimes)}${if (o.chaqueMois != null) " | chaque ${o.chaqueMois!}" else ""}");
    }
}

method main(args: string[]) {
    let fichier = Document<Budget> { path: "${args[0]}/budget.json" };
    let w = Window("Essai", 1000, 700);
    let noel = date(2026, 12, 25);
    let e = Essai { app: App { page: Page(w), fichier: fichier, calendrier: () => noel, budget: relisLe(fichier), mois: date(2026, 12, 1) } };
    let app = e.app;
    e.dis("au début");

    // Une dépense, tout au clavier.
    e.avecCtrl(110);
    app.formulaire!.jour = "24/12/2026";
    e.ecris("42,5");
    e.touche(TAB);
    e.ecris("Marché");
    e.dis("Ctrl+N");
    e.touche(ENTREE);
    e.dis("sans catégorie");
    e.clic(310, 420);
    e.dis("catégorie");
    e.touche(ENTREE);
    e.dis("Entrée");
    dernieres(app.budget, 1);

    // Une autre : la catégorie se devine au libellé. Échap abandonne.
    e.clic(916, 32);
    e.ecris("8");
    e.clic(400, 350);
    e.ecris("marché");
    e.clic(127, 32);        // derrière la boîte, rien ne répond
    e.clic(916, 32);
    e.dis("devinée");
    e.touche(ECHAP);
    e.dis("Échap");

    // Un revenu qui revient chaque mois.
    app.formulaire = nouvelle(app.mois, noel);
    e.avance();
    e.clic(410, 190);
    app.formulaire!.jour = "01/12/2026";
    e.ecris("1850");
    e.dis("revenu");
    e.clic(310, 420);
    e.clic(280, 502);
    e.dis("chaque mois");
    e.clic(667, 550);
    e.dis("Enregistrer");
    dernieres(app.budget, 1);

    // Modifier par un double clic, changer d'avis, puis supprimer au clavier.
    e.doubleClic(200, 156);
    e.dis("double clic");
    for (let i in 1..5) { e.touche(EFFACE); }
    e.ecris("50");
    e.touche(ENTREE);
    e.dis("modifiée");
    e.touche(SUPPR);
    e.dis("supprimée");
    e.avecCtrl(122);
    e.dis("Ctrl+Z");
    e.avecCtrl(122);
    e.dis("Ctrl+Z encore");
    e.avecCtrl(121);
    e.avecCtrl(121);
    e.dis("Ctrl+Y deux fois");
    e.avecCtrl(122);
    println("dans le fichier : ${fromJson<Budget>(readFile(fichier.path!)!).operations.length}");

    // Chercher ne laisse pas Suppr effacer une opération.
    e.clic(200, 156);
    e.clic(200, 98);
    e.touche(SUPPR);
    e.dis("Suppr dans la recherche");
    e.ecris("sal");
    e.touche(SUPPR);
    println("recherche : ${app.mensuel.cherche} ${app.budget.duMois(app.mois, app.mensuel.cherche).map(o => o.libelle)}");
    e.dis("après Suppr");
    e.clic(616, 98);
    println("effacée : [${app.mensuel.cherche}]");
    e.clic(820, 318);
    println("une catégorie : [${app.mensuel.cherche}]");
    e.clic(820, 318);
    println("la même : [${app.mensuel.cherche}]");

    // D'un mois et d'une année à l'autre.
    e.touche(DROITE);
    e.dis("flèche");
    e.clic(418, 32);
    e.clic(418, 32);
    e.dis("deux mois avant");
    e.clic(127, 32);
    e.touche(GAUCHE);
    e.dis("une année avant");
    e.touche(DROITE);
    e.clic(920, 300);
    e.dis("clic sur décembre");

    // Les catégories : une limite, un nom déjà pris, un nouveau nom, une couleur, une de plus et une de moins.
    e.clic(228, 32);
    e.clic(200, 109);
    e.clic(700, 210);
    e.ecris("300");
    e.touche(ENTREE);
    println(toJson(app.budget.categories[0]));
    e.clic(860, 138);
    for (let i in 1..7) { e.touche(EFFACE); }
    e.ecris("Santé");
    e.clic(687, 405);
    println(app.budget.categories[0].nom);
    e.clic(860, 138);
    e.ecris(" et courses");
    e.clic(687, 405);
    e.clic(818, 283);
    println("${toJson(app.budget.categories[0])} ${app.budget.operations.map(o => o.categorie)}");
    e.clic(788, 592);
    e.clic(788, 592);
    println(app.budget.categories.map(c => c.nom).slice(9, 11));
    e.clic(820, 405);
    println("${app.budget.categories.length} catégories");
    e.avecCtrl(122);
    println("${app.budget.categories.length} catégories");

    // Un autre programme modifie le fichier : rien ne se perd.
    let autre = Document<Budget> { path: fichier.path };
    let b = relisLe(autre);
    println(importe(b, "23/12/2026;Train;-58\n22/12/2026;Train;-58\n"));
    autre.save(b);
    app.change("Trop tard", () => { app.budget.operations.clear(); });
    e.dis("changé ailleurs");
    importe(b, "21/12/2026;Vélo;-10\n");
    autre.save(b);
    sleep(1.1);
    e.avance();
    e.dis("relu tout seul");

    // Importer et exporter, par le choix d'un fichier.
    let reponse = getEnv("REPONSE")!;
    writeFile("${args[0]}/releve.csv", "20/12/2026;Cadeaux;-30\n20/12/2026;Cadeaux;-30\nquoi;?\n");
    e.clic(712, 32);
    println("renoncé : ${app.budget.operations.length}");
    writeFile(reponse, "${args[0]}/releve.csv");
    e.clic(712, 32);
    e.dis("importé");
    e.clic(712, 32);
    e.dis("une deuxième fois");
    e.avecCtrl(122);
    e.dis("Ctrl+Z");
    e.avecCtrl(121);
    writeFile(reponse, "${args[0]}/absent.csv");
    e.clic(712, 32);
    writeFile(reponse, "${args[0]}/tout.csv");
    e.clic(802, 32);
    println(readFile("${args[0]}/tout.csv")! == releve(app.budget));

    // Une année entière : la molette, la fin de la liste et chaque écran.
    app.budget = budgetDExemple(noel);
    app.ecran = 0;
    e.avance();
    let duMois = app.budget.duMois(app.mois, "");
    e.touche(FIN);
    e.touche(ENTREE);
    println("${app.formulaire!.libelle == duMois.last().libelle} ${app.formulaire!.montant == amount(abs(duMois.last().centimes))}");
    e.clic(545, 550);
    pousse_molette(0, 100);
    e.avance();
    pousse_molette(0, -1);
    e.avance();
    e.doubleClic(200, 156);
    println("${app.formulaire!.libelle == duMois[2].libelle} ${app.formulaire!.montant == amount(abs(duMois[2].centimes))}");
    e.touche(ECHAP);
    e.clic(200, 200);       // une autre ligne : si vite, la même serait un double clic
    pousse_touche(0, BAS, true, false);
    for (let i in 1..4) { pousse_touche(0, BAS, true, true); e.avance(); }      // la touche reste enfoncée
    pousse_touche(0, BAS, true, true);
    w.show();
    app.dessine();
    println("la ligne ${app.mensuel.operations.selected}, et dans l'autre liste ${app.mensuel.categories.selected}");
    for (let x in 0..9) { for (let y in 0..6) { e.clic(x * 100 + 50, y * 100 + 50); } }     // partout, au hasard
    println("toujours là");

    // Un fichier illisible : la version d'avant, ou rien.
    clique(405, 397);
    println(demandeLaCopie(app.page, "budget.json, ligne 1", true));
    clique(405, 397);
    clique(208, 397);
    println("${demandeLaCopie(app.page, "budget.json, ligne 1", false)} ${w.isOpen()}");
}
