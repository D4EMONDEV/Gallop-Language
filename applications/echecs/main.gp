// Mes échecs. Dans ce dossier :
//
//     gallop run                          rouvre la partie en cours
//     gallop run partie.pgn               revoit une partie enregistrée
//     gallop run exemple                  une partie célèbre, à finir en deux coups : rien n'est gardé
//     gallop run cherche "POSITION"       le meilleur coup d'une position écrite en FEN
//     gallop run duel 3 5                 l'ordinateur contre lui-même, à deux niveaux
import app;
import cerveau;
import commands;
import documents;
import duel;
import elements;
import exemple;
import fichier;
import notation;
import partie;
import position;
import son;

method(int) main(args: string[]) {
    let c = Commands("Mes échecs");
    c.command("[FICHIER]", "revoit cette partie .pgn, ou rouvre la partie en cours", a => {
        let chemin = a.find("FICHIER") ?? return ouvre(fichierHabituel(), null);
        if (!chemin.toLower().endsWith(".pgn")) { throw CommandError { message: "« ${chemin} » n'est ni une commande, ni un fichier .pgn. « --help » montre les commandes." }; }
        let texte = readFile(chemin) ?? throw CommandError { message: "Impossible de lire ${chemin}" };
        return ouvre(null, texte);
    });
    c.command("exemple", "une partie célèbre, à finir en deux coups : rien n'est gardé", a => ouvre(null, null));
    c.command("cherche POSITION [--secondes N]", "le meilleur coup d'une position écrite en FEN", a => cherche(a.text("POSITION"), a.number("--secondes") ?? 5));
    c.command("duel NIVEAU AUTRE [--parties N]", "l'ordinateur contre lui-même : les niveaux vont de 1 à ${lesNiveaux().length}", a => {
        faisUnDuel(niveauNomme(a.text("NIVEAU")), niveauNomme(a.text("AUTRE")), max(1, a.number("--parties") ?? 10));
        return 0;
    });
    return c.run(args);
}

// La partie de ce fichier. Sans lui, celle de ce texte .pgn, à revoir, ou celle de l'exemple : rien n'est gardé.
private method(int) ouvre(chemin: string?, pgn: string?) {
    try {
        let app = App(Page(Window("Mes échecs", int(LARGEUR), int(HAUTEUR))), Document<PartieGardee> { path: chemin }, bruitDUnePiece());
        if (chemin != null) {
            try { app.ouvre(app.fichier.read() ?? PartieGardee { }); } catch (e: DocumentError) { app.ouvre(app.fichier.previous() ?? PartieGardee { }); app.dis("La partie gardée ne se lit plus"); }
        } else {
            let partie = lisLePgn(pgn ?? A_L_OPERA);
            app.ouvre(PartieGardee { depart: partie.depart, coups: partie.coups.map(c => enCases(c)), ordinateur: if (pgn == null) "noirs" else null, niveau: 4 });
            if (pgn == null) { app.dis("Les Blancs font mat en deux coups"); } else { app.montre(0); }
        }
        montre(app);
    } catch (e: PartieIllisible) { eprintln(e.message); return 1; }
    catch (e: MediaError) { eprintln("Pas de fenêtre : ${e.message}"); return 1; }
    return 0;
}

private method montre(app: App) {
    while (app.page.window.isOpen()) {
        app.dessine();
        app.page.window.show();
        let attente = app.attente();
        if (attente > 0) { app.page.window.waitForInput(attente); }
    }
    app.arreteLaRecherche();
}

private method(int) cherche(texte: string, secondes: int) {
    let p = lisLaPosition(texte) ?? throw CommandError { message: "« ${texte} » n'est pas une position. Celle du départ s'écrit « ${POSITION_DE_DEPART} »." };
    if (p.coupsPermis().length == 0) { println(if (p.estEnEchec()) "Échec et mat" else "Pat"); return 0; }
    let nouvelles = Channel<Avis>();
    let tache = start(() => { let a = reflechis(p, lesNiveaux().last().reglage with { secondes: double(max(1, secondes)) }, nouvelles); nouvelles.close(); return a; });
    for (let a in nouvelles) { eprintln("${"${a.profondeur}".alignRight(2)} coups d'avance : ${enNote(a.note).alignRight(9)}  ${enSuite(p, a.suite)}"); }
    println(ecrisLeCoup(p, tache.wait().coup, FRANCAIS));
    return 0;
}

// « +1,35 » : l'avance de celui qui joue, en pions.
method(string) enNote(note: int) {
    if (estUnMat(note)) { let n = coupsAvantLeMat(note); return if (n > 0) "mat en ${n}" else "maté en ${-n}"; }
    let centiemes = "${abs(note) % 100}".alignRight(2).replace(" ", "0");
    return "${if (note < 0) "-" else "+"}${abs(note) / 100},${centiemes}";
}

private method(string) enSuite(p: Position, coups: int[]) {
    let mots: string[] = [];
    for (let c in coups) { mots.push(ecrisLeCoup(p, c, FRANCAIS)); p.joue(c); }
    for (let _ in coups) { p.reprends(); }
    return mots.join(" ");
}

private method(Niveau) niveauNomme(texte: string) {
    let tous = lesNiveaux();
    let rang = texte.toInt() ?? (tous.map(n => n.nom.toLower()).indexOf(texte.toLower()) ?? -1) + 1;
    if (rang < 1 || rang > tous.length) { throw CommandError { message: "« ${texte} » n'est pas un niveau. Il y a : ${tous.map(n => n.nom).join(", ")}." }; }
    return tous[rang - 1];
}

private method faisUnDuel(a: Niveau, b: Niveau, parties: int) {
    let s = duel(a.reglage, b.reglage, parties);
    println("${a.nom} contre ${b.nom}, en ${parties} parties : ${s.gagnees} gagnées, ${s.nulles} nulles, ${s.perdues} perdues");
}
