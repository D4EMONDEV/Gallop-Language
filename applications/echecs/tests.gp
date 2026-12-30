// gallop test
import cerveau;
import exemple;
import fichier;
import notation;
import ouvertures;
import partie;
import position;
import valeur;

private method(Position) la(fen: string) { return lisLaPosition(fen)!; }
private method(string) nom(fen: string, cases: string) { let p = la(fen); return ecrisLeCoup(p, lisLesCases(p, cases)!, FRANCAIS); }
private method(string) meilleur(fen: string, reglage: Reglage) { let p = la(fen); return ecrisLeCoup(p, reflechis(p, reglage, null).coup, FRANCAIS); }

// Une partie jouée n'importe comment. `chaque` voit chaque position, et le coup qui va s'y jouer.
private method auHasard(graine: int, chaque: (Position, int) => void) {
    seedRandom(graine);
    let p = la(POSITION_DE_DEPART);
    for (let _ in 1..150) {
        let permis = p.coupsPermis();
        if (permis.length == 0) { return; }
        let c = permis.pick();
        chaque(p, c);
        p.joue(c);
    }
}

// Les nombres de suites possibles que tous les programmes d'échecs doivent trouver.
test "chaque pièce va où elle doit" {
    check(denombre(la(POSITION_DE_DEPART), 4) == 197_281);
    check(denombre(la("r3k2r/p1ppqpb1/bn2pnp1/3PN3/1p2P3/2N2Q1p/PPPBBPPP/R3K2R w KQkq - 0 1"), 3) == 97_862);
    check(denombre(la("8/2p5/3p4/KP5r/1R3p1k/8/4P1P1/8 w - - 0 1"), 5) == 674_624);
    check(denombre(la("r3k2r/Pppp1ppp/1b3nbN/nP6/BBP1P3/q4N2/Pp1P2PP/R2Q1RK1 w kq - 0 1"), 4) == 422_333);
    check(denombre(la("rnbq1k1r/pp1Pbppp/2p5/8/2B5/8/PPP1NnPP/RNBQK2R w KQ - 1 8"), 3) == 62_379);
}

test "reprendre un coup remet tout, et rien ne se perd en route" {
    for (let graine in 1..12) {
        auHasard(graine, (p, c) => {
            let avant = ecrisLaPosition(p);
            for (let x in p.coupsPermis()) {
                let empreinte = p.empreinte;
                let pions = p.pions;
                let points = p.points;
                check(p.joue(x));
                p.reprends();
                check(p.empreinte == empreinte && p.pions == pions && p.points == points);
            }
            check(ecrisLaPosition(p) == avant);
            let neuve = la(avant);
            check(neuve.empreinte == p.empreinte && neuve.pions == p.pions && neuve.points == p.points);
        });
    }
}

test "chaque coup a son nom, qui le retrouve" {
    for (let graine in 20..26) {
        auHasard(graine, (p, c) => {
            for (let x in p.coupsPermis()) {
                check(lisLeCoup(p, ecrisLeCoup(p, x, FRANCAIS), FRANCAIS) == x);
                check(lisLesCases(p, enCases(x)) == x);
            }
            check(lisLeCoup(p, ecrisLeCoup(p, c, ANGLAIS), ANGLAIS) == c);
        });
    }
}

test "la notation des coups" {
    check(nom(POSITION_DE_DEPART, "g1f3") == "Cf3" && nom(POSITION_DE_DEPART, "e2e4") == "e4");
    check(nom("4k3/8/8/8/8/8/8/R3K2R w KQ - 0 1", "e1g1") == "O-O" && nom("4k3/8/8/8/8/8/8/R3K2R w KQ - 0 1", "e1c1") == "O-O-O");
    check(nom("4k3/8/8/8/8/8/4K3/R6R w - - 0 1", "a1d1") == "Tad1");              // l'autre tour y va aussi
    check(nom("R7/8/8/4k3/8/8/4K3/R7 w - - 0 1", "a1a4") == "T1a4");
    check(nom("6k1/8/8/8/4Q2Q/8/8/K6Q w - - 0 1", "h4e1") == "Dh4e1");              // et là, il faut les deux
    check(nom("8/P5k1/8/8/8/8/6K1/8 w - - 0 1", "a7a8C") == "a8=C" && nom("1r4k1/P7/8/8/8/8/6K1/8 w - - 0 1", "a7b8D") == "axb8=D+");
    check(nom("4k3/8/8/3pP3/8/8/8/4K3 w - d6 0 2", "e5d6") == "exd6");
    check(nom("6k1/5ppp/8/8/8/8/8/K3R3 w - - 0 1", "e1e8") == "Te8#");
    let p = la(POSITION_DE_DEPART);
    check(lisLeCoup(p, "Cg1f3", FRANCAIS) == lisLeCoup(p, "Cf3!?", FRANCAIS) && lisLeCoup(p, "Cf4", FRANCAIS) == null && lisLeCoup(p, "", FRANCAIS) == null);
    check(lisLeCoup(la("4k3/8/8/8/8/8/8/4K2R w K - 0 1"), "0-0", FRANCAIS) != null);
}

test "une position impossible est refusée" {
    for (let mauvaise in ["", "bonjour", "8/8/8/8/8/8/8/8 w - - 0 1", "4k3/8/8/8/8/8/8/8 w - - 0 1", "4k3/8/8/8/8/8/8/4K4 w - - 0 1", "4k3/8/8/8/8/8/4K3 w - - 0 1",
        "4k3/8/8/8/8/8/8/4K3 x - - 0 1", "4k2P/8/8/8/8/8/8/4K3 w - - 0 1", "4k3/4R3/8/8/8/8/8/4K3 w - - 0 1", "4k3/9/8/8/8/8/8/4K3 w - - 0 1", "4k3/8/8/8/8/8/8/K3K3 w - - 0 1",
        "kQQQQQQQ/QQQQQQQQ/QQQQQQQQ/8/8/8/8/K7 w - - 0 1", "4k3/8/8/8/8/8/8/4K3"]) { check(lisLaPosition(mauvaise) == null); }
    // Des roques et une prise en passant qui n'existent pas sont oubliés.
    check(ecrisLaPosition(la("4k3/8/8/8/8/8/8/4K2R w KQkq e6 3 9")) == "4k3/8/8/8/8/8/8/4K2R w K - 3 9");
}

test "les fins de partie" {
    let finDe = (fen: string) => pourquoi(Partie(fen).fin()!);
    check(finDe("7k/5Q2/6K1/8/8/8/8/8 b - - 0 1") == "Pat");
    check(finDe("4k3/8/8/8/8/8/8/2B1K3 w - - 0 1") == "Plus assez de pièces pour un mat");
    check(finDe("4kb2/8/8/8/8/8/8/2B1K3 w - - 0 1") == "Plus assez de pièces pour un mat");         // deux fous sur la même couleur
    check(Partie("4k1b1/8/8/8/8/8/8/2B1K3 w - - 0 1").fin() == null && Partie("4k3/8/8/8/8/8/P7/4K3 w - - 0 1").fin() == null);
    check(finDe("4k3/8/8/8/8/8/R7/4K3 w - - 100 80") == "Cinquante coups sans prise");
    let p = Partie(POSITION_DE_DEPART);
    for (let i in 1..8) { check(p.fin() == null); p.joue(lisLeCoup(p.position, ["Cf3", "Cf6", "Cg1", "Cg8"][(i - 1) % 4], FRANCAIS)!); }
    check(pourquoi(p.fin()!) == "Trois fois la même position" && resultat(p.fin()) == "1/2-1/2");
    p.reprends();
    check(p.fin() == null && p.noms.length == 7);
    p.abandon = NOIRS;
    check(resultat(p.fin()) == "1-0" && gagnant(p.fin()!) == BLANCS);
}

test "les ouvertures sont jouables, et chacune retrouve son nom" {
    let connues = lesOuvertures();
    check(connues.length > 50);
    for (let o in connues) {
        let p = Partie(POSITION_DE_DEPART);
        for (let c in o.coups) { p.joue(lisLeCoup(p.position, c, FRANCAIS)!); }
        check(nomDeLOuverture(connues, p.noms) == o.nom);
        for (let c in o.suite) { p.joue(lisLeCoup(p.position, c, FRANCAIS)!); }
    }
    check(nomDeLOuverture(connues, ["a4"]) == null && coupHabituel(connues, ["a4"]) == null);
    check(coupHabituel(connues, ["e4", "e6"]) == "d4" && coupHabituel(connues, []) != null);
}

// La même position, vue de l'autre côté.
private method(string) miroir(fen: string) {
    let m = fen.split(' ');
    let rangees = m[0].split('/');
    let autre = (t: string) => t.toBytes().map(o => if (o >= 97) o - 32 else if (o >= 65) o + 32 else o).toText()!;
    return "${(0..7).map(i => autre(rangees[7 - i])).join("/")} ${if (m[1] == "w") "b" else "w"} - - 0 1";
}

test "l'ordinateur juge pareil des deux côtés" {
    let juge = Juge();
    for (let graine in 40..50) {
        auHasard(graine, (p, _) => { check(juge.valeur(p) == juge.valeur(la(miroir(ecrisLaPosition(p))))); });
    }
}

test "il trouve les mats, et ne laisse rien traîner" {
    let r = Reglage { profondeur: 8, secondes: 30.0 };
    check(meilleur("6k1/5ppp/8/8/8/8/8/K3R3 w - - 0 1", r) == "Te8#");
    let opera = lisLePgn(A_L_OPERA);
    let avis = reflechis(opera.position, r, null);
    check(ecrisLeCoup(opera.position, avis.coup, FRANCAIS) == "Db8+" && estUnMat(avis.note) && coupsAvantLeMat(avis.note) == 2);
    check(avis.suite.length == 3);
    check(meilleur("2rr3k/pp3pp1/1nnqbN1p/3pN3/2pP4/2P3Q1/PPB4P/R4RK1 w - - 0 1", r) == "Dg6");
    check(meilleur("r1bq2rk/pp3pbp/2p1p1pQ/7P/3P4/2PB1N2/PP3PPR/2KR4 w - - 0 1", r) == "Dxh7+");
    check(meilleur("4k3/8/8/3q4/8/4N3/8/4K3 w - - 0 1", r) == "Cxd5");
    check(meilleur("7k/8/5K2/6Q1/8/8/8/8 w - - 0 1", r) != "Dg6");                  // ce serait pat
    check(reflechis(la("7k/8/8/8/8/8/r7/1r5K w - - 0 1"), r, null).coup == 0);      // il est mat : aucun coup
    check(coupsAvantLeMat(29_997) == 2 && coupsAvantLeMat(-29_998) == -1 && coupsAvantLeMat(29_999) == 1);
}

test "il s'arrête quand on le lui demande" {
    let p = la(POSITION_DE_DEPART);
    let debut = clock();
    for (let i in 0..12) {
        let nouvelles = Channel<Avis>();
        let t = start(() => reflechis(p, Reglage { secondes: 60.0 }, nouvelles));
        sleep(0.01 * i);
        t.cancel();
        try { check(p.coupsPermis().contains(t.wait().coup)); } catch (e: TaskCancelled) { }
    }
    check(clock() - debut < 20);
}

test "chaque niveau joue des coups permis" {
    for (let n in lesNiveaux()) {
        auHasard(60, (p, _) => { if (p.numero % 12 == 0) { check(p.coupsPermis().contains(reflechis(p, n.reglage with { secondes: 0.02 }, null).coup)); } });
    }
}

test "un fichier .pgn se relit" {
    for (let graine in 70..75) {
        let partie = Partie(POSITION_DE_DEPART);
        auHasard(graine, (p, c) => { partie.joue(c); });
        let relue = lisLePgn(ecrisLePgn(partie, "Zoé", "Max", date(2026, 12, 30)));
        check(relue.coups == partie.coups && relue.noms == partie.noms);
    }
    let finale = Partie("4k3/8/8/8/8/8/r7/4K3 b - - 0 31");
    finale.joue(lisLesCases(finale.position, "a2a1")!);
    let texte = ecrisLePgn(finale, "?", "?", date(2026, 1, 2));
    check(texte.contains("[Date \"2026.01.02\"]") && texte.contains("[FEN \"4k3/8/8/8/8/8/r7/4K3 b - - 0 31\"]") && texte.contains("\n31... Ra1+ *\n"));
    check(lisLePgn(texte).noms == ["Ta1+"]);
    let notee = lisLePgn("[White \"?\"]\n\n1. e4 {le pion (du roi)} e5 (1... c5 2. Nf3 (2. c3 d5)) 2.Nf3! $1 Nc6 ; la suite\n3. Bb5 a6 1/2-1/2\n\n[White \"Une autre\"]\n\n1. d4 *\n");
    check(notee.noms == ["e4", "e5", "Cf3", "Cc6", "Fb5", "a6"]);
    check(lisLePgn("1. e4 e5 2. Cf3 Cc6").noms.length == 4);                        // écrit en français
}

private method(string) refus(texte: string) { try { lisLePgn(texte); return ""; } catch (e: PartieIllisible) { return e.message; } }
test "un fichier .pgn abîmé dit pourquoi" {
    check(refus("1. e4 e5 2. Nf6") == "Au coup 2, « Nf6 » n'est pas un coup possible.");
    check(refus("") == "Ce fichier ne contient aucune partie.");
    check(refus("[FEN \"8/8 w\"]\n\n*") == "La position de départ est impossible : 8/8 w");
}

test "la partie gardée se rejoue, même abîmée" {
    let g = PartieGardee { coups: ["e2e4", "e7e5", "g1f3"], abandon: "noirs" };
    let p = rejoue(fromJson<PartieGardee>(toJson(g)));
    check(p.noms == ["e4", "e5", "Cf3"] && p.abandon == NOIRS);
    check(rejoue(PartieGardee { coups: ["e2e4", "e2e4", "g1f3"] }).noms == ["e4"]);
    check(rejoue(PartieGardee { depart: "n'importe quoi" }).depart == POSITION_DE_DEPART);
}

test "les coups se numérotent, même quand les Noirs commencent" {
    let p = Partie("4k3/8/8/8/8/8/r7/4K3 b - - 0 31");
    for (let c in ["a2a3", "e1d1", "a3a4"]) { p.joue(lisLesCases(p.position, c)!); }
    check((0..2).map(i => p.numero(i)) == [31, 32, 32] && (0..2).map(i => p.estAuxBlancs(i)) == [false, true, false]);
}
