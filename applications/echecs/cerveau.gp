// L'ordinateur qui réfléchit. Il regarde un coup plus loin, puis deux, puis trois, tant qu'il en a le temps, et écarte au passage tout ce qui ne peut plus
// changer son choix : une réponse qui réfute un coup suffit, inutile de chercher la meilleure.
import position;
import valeur;

let MAT = 30_000;                               // moins le nombre de demi-coups qu'il faut pour y arriver
private let INFINI = 32_000;
private let ETAGES = 100;                       // au plus, l'un sur l'autre
private let RETENUES = 1 << 18;                 // positions dont chaque chercheur se souvient
private let EXACTE = 0;                         // ce que veut dire une note retenue
private let AU_MOINS = 1;
private let AU_PLUS = 2;

private let PRIX = [0, 100, 325, 335, 500, 1000, 5000];

// Ce que l'ordinateur a le droit de faire.
struct Reglage {
    profondeur: int = 60;                       // demi-coups regardés en entier
    secondes: double = 1.0;
    hasard: int = 0;                            // il se trompe d'au plus autant, en centièmes de pion, sur chaque coup
}

// Où il en est, puis ce qu'il a décidé.
struct Avis {
    coup: int = 0;
    note: int = 0;                              // pour celui qui joue
    profondeur: int = 0;
    noeuds: int = 0;
    suite: int[] = [];                          // ce à quoi il s'attend, à partir de ce coup
}

method(bool) estUnMat(note: int) { return abs(note) > MAT - 200; }

// Combien de coups avant le mat ; négatif pour celui qui le subit.
method(int) coupsAvantLeMat(note: int) { return if (note > 0) (MAT - note + 1) / 2 else -((MAT + note + 1) / 2); }

class Chercheur {
    let p: Position;
    let finAu: double;                          // quand s'arrêter, d'après clock()
    var noeuds: int = 0;
    var estArrete: bool = false;                // le temps est écoulé, ou on le lui a demandé : ses dernières notes ne valent rien
    private let juge: Juge = Juge();
    private let empreintes: int[] = [0; RETENUES].copy();
    private let notes: int[] = [0; RETENUES].copy();         // coup, note, profondeur et sorte de note, dans un seul nombre
    private let listes: int[][] = [];           // les coups de chaque étage
    private let poids: int[][] = [];            // et l'ordre où les essayer
    private let tueurs: int[] = [0; 2 * ETAGES + 8].copy();         // un coup qui en a réfuté un autre au même étage sert souvent encore
    private let histoire: int[] = [0; 16 * 128].copy();             // ce que chaque pièce a réfuté en allant sur chaque place
    private let reductions: int[] = [];

    constructor(p: Position, finAu: double) {
        this.p = p;
        this.finAu = finAu;
        for (let _ in 0..ETAGES + 4) { listes.push([]); poids.push([]); }
        for (let i in 0..<64 * 64) {
            let profondeur = i / 64;
            let rang = i % 64;
            reductions.push(if (profondeur < 3 || rang < 3) 0 else int(0.6 + log(double(profondeur)) * log(double(rang)) / 2.1));
        }
    }

    // La note de ce coup pour celui qui le joue, si elle est entre alpha et beta ; sinon, de quel côté elle est.
    method(int) noteDuCoup(coup: int, alpha: int, beta: int, profondeur: int) {
        if (!p.joue(coup)) { return -INFINI; }
        let echec = p.estEnEchec();
        let note = -cherche(-beta, -alpha, profondeur - 1 + (if (echec) 1 else 0), 1, echec, true);
        p.reprends();
        return note;
    }

    private method regardeLHeure() { if (clock() > finAu || isCancelled()) { estArrete = true; } }

    private method(int) cherche(debut: int, beta: int, profondeur: int, etage: int, echec: bool, peutPasser: bool) {
        if (profondeur <= 0) { return calme(debut, beta, etage); }
        noeuds++;
        if (noeuds & 1023 == 0) { regardeLHeure(); }
        if (estArrete) { return 0; }
        if (p.sansPrise >= 100 || p.dejaVue() > 0 || p.manqueDePieces()) { return 0; }
        if (etage >= ETAGES) { return juge.valeur(p); }
        var alpha = max(debut, etage - MAT);                    // un mat plus court est déjà trouvé
        if (alpha >= beta) { return alpha; }
        let estLarge = beta - alpha > 1;

        // A-t-on déjà vu cette position ?
        let place = p.empreinte & RETENUES - 1;
        var prefere = 0;
        if (empreintes[place] == p.empreinte) {
            let su = notes[place];
            prefere = su & 0xFFFFF;
            let note = duSouvenir((su >> 20 & 0xFFFF) - INFINI, etage);
            if (!estLarge && su >> 36 & 0xFF >= profondeur) {
                match (su >> 44) {
                    EXACTE => { return note; }
                    AU_MOINS => { if (note >= beta) { return note; } }
                    else => { if (note <= alpha) { return note; } }
                }
            }
        }

        let estime = if (echec) -INFINI else juge.valeur(p);
        if (!estLarge && !echec && abs(beta) < MAT - 200) {
            // Il est déjà si bien que ce n'est pas la peine de chercher.
            if (profondeur <= 4 && estime - 85 * profondeur >= beta) { return estime; }
            // Même en laissant jouer l'autre deux fois, il reste bien.
            if (peutPasser && profondeur >= 3 && estime >= beta && aUnePiece()) {
                p.passeSonTour();
                let note = -cherche(-beta, 1 - beta, profondeur - 3 - profondeur / 4, etage + 1, false, false);
                p.reprendsSonTour();
                if (estArrete) { return 0; }
                if (note >= beta) { return if (estUnMat(note)) beta else note; }
            }
        }
        let sansEspoir = !estLarge && !echec && profondeur <= 3 && estime + 90 + 110 * profondeur <= alpha;

        let coups = listes[etage];
        let ordre = poids[etage];
        coups.clear();
        p.ajouteLesCoups(coups, false);
        pese(coups, ordre, prefere, etage);
        var meilleure = -INFINI;
        var choisi = 0;
        var joues = 0;
        for (let i in 0..<coups.length) {
            let c = suivant(coups, ordre, i);
            let estTranquille = p.cases[arrivee(c)] == 0 && promotion(c) == 0;
            if (joues > 0 && estTranquille && meilleure > 200 - MAT) {
                if (sansEspoir) { continue; }
                if (!estLarge && !echec && profondeur <= 3 && joues > 5 + 3 * profondeur * profondeur) { continue; }
            }
            if (!p.joue(c)) { continue; }
            joues++;
            let donneEchec = p.estEnEchec();
            let reste = profondeur - 1 + (if (donneEchec) 1 else 0);
            var note = 0;
            if (joues == 1) { note = -cherche(-beta, -alpha, reste, etage + 1, donneEchec, true); }
            else {
                // Les coups suivants sont sans doute moins bons : on les regarde de moins près, et de nouveau s'ils surprennent.
                var moins = if (estTranquille && !echec && !donneEchec) reductions[min(profondeur, 63) * 64 + min(joues, 63)] else 0;
                if (moins > 0 && estLarge) { moins--; }
                note = -cherche(-alpha - 1, -alpha, reste - moins, etage + 1, donneEchec, true);
                if (note > alpha && moins > 0) { note = -cherche(-alpha - 1, -alpha, reste, etage + 1, donneEchec, true); }
                if (note > alpha && note < beta) { note = -cherche(-beta, -alpha, reste, etage + 1, donneEchec, true); }
            }
            p.reprends();
            if (estArrete) { return 0; }
            if (note <= meilleure) { continue; }
            meilleure = note;
            if (note <= alpha) { continue; }
            alpha = note;
            choisi = c;
            if (note >= beta) {
                if (estTranquille) { retiensLaRefutation(coups, i, c, profondeur, etage); }
                break;
            }
        }
        if (joues == 0) { return if (echec) etage - MAT else 0; }
        let genreDeNote = if (meilleure >= beta) AU_MOINS else if (choisi != 0) EXACTE else AU_PLUS;
        retiens(place, if (choisi != 0) choisi else prefere, meilleure, min(profondeur, 255), genreDeNote, etage);
        return meilleure;
    }

    // Seulement les prises, jusqu'à ce qu'il n'y en ait plus d'utile : juger au milieu d'un échange de pièces n'aurait pas de sens.
    private method(int) calme(debut: int, beta: int, etage: int) {
        noeuds++;
        if (noeuds & 1023 == 0) { regardeLHeure(); }
        if (estArrete) { return 0; }
        let estime = juge.valeur(p);
        if (estime >= beta || etage >= ETAGES) { return estime; }
        var alpha = max(debut, estime);
        var meilleure = estime;
        let coups = listes[etage];
        let ordre = poids[etage];
        coups.clear();
        p.ajouteLesCoups(coups, true);
        pese(coups, ordre, 0, etage);
        for (let i in 0..<coups.length) {
            let c = suivant(coups, ordre, i);
            if (ordre[i] < 0) { break; }                                // une pièce contre un pion défendu, et tout ce qui suit est pire
            let gain = PRIX[sorte(p.cases[arrivee(c)])] + (if (promotion(c) == DAME) 900 else 0);
            if (estime + gain + 180 <= alpha) { continue; }
            if (!p.joue(c)) { continue; }
            let note = -calme(-beta, -alpha, etage + 1);
            p.reprends();
            if (estArrete) { return 0; }
            if (note > meilleure) { meilleure = note; }
            if (note > alpha) { alpha = note; }
            if (alpha >= beta) { break; }
        }
        return meilleure;
    }

    private method(bool) aUnePiece() {
        let debut = p.trait << 4;
        for (let i in debut + 1..<debut + p.combien[p.trait]) { if (sorte(p.cases[p.listes[i]]) != PION) { return true; } }
        return false;
    }

    // --- L'ordre des coups : plus le bon vient tôt, moins il y a de travail ---

    private method pese(coups: int[], ordre: int[], prefere: int, etage: int) {
        ordre.clear();
        for (let c in coups) {
            let prise = sorte(p.cases[arrivee(c)]);
            let piece = p.cases[depart(c)];
            ordre.push(
                if (c == prefere) 1 << 30
                else if (prise != 0) prixDeLaPrise(prise, sorte(piece), arrivee(c)) + (if (promotion(c) == DAME) 9000 else 0)
                else if (promotion(c) != 0) (if (promotion(c) == DAME) 1 << 28 else -10)
                else if (genre(c) == EN_PASSANT) (1 << 28) + 900
                else if (c == tueurs[2 * etage]) (1 << 27) + 1
                else if (c == tueurs[2 * etage + 1]) 1 << 27
                else histoire[piece << 7 | arrivee(c)]
            );
        }
    }
    // La plus grosse prise d'abord, par la plus petite pièce. Donner plus que l'on ne prend vient en dernier.
    private method(int) prixDeLaPrise(prise: int, avec: int, ou: int) {
        let perd = PRIX[avec] > PRIX[prise] + 50 && avec != ROI && p.estDefendueParUnPion(ou, autre(p.trait));
        return (if (perd) -(1 << 28) else 1 << 28) + PRIX[prise] * 10 - PRIX[avec] / 10;
    }

    // Met à cette place le meilleur de ceux qui restent.
    private method(int) suivant(coups: int[], ordre: int[], rang: int) {
        var meilleur = rang;
        for (let i in rang + 1..<ordre.length) { if (ordre[i] > ordre[meilleur]) { meilleur = i; } }
        let c = coups[meilleur];
        if (meilleur != rang) {
            coups[meilleur] = coups[rang];
            coups[rang] = c;
            let n = ordre[meilleur];
            ordre[meilleur] = ordre[rang];
            ordre[rang] = n;
        }
        return c;
    }

    private method retiensLaRefutation(coups: int[], rang: int, c: int, profondeur: int, etage: int) {
        if (tueurs[2 * etage] != c) { tueurs[2 * etage + 1] = tueurs[2 * etage]; tueurs[2 * etage] = c; }
        let bonus = min(profondeur * profondeur, 400);
        for (let i in 0..rang) {
            let essaye = coups[i];
            if (p.cases[arrivee(essaye)] != 0) { continue; }
            let k = p.cases[depart(essaye)] << 7 | arrivee(essaye);
            histoire[k] += (if (i == rang) bonus else -bonus) * 32 - histoire[k] * bonus / 512;
        }
    }

    // --- Ce que l'on retient ---

    private method retiens(place: int, c: int, note: int, profondeur: int, genreDeNote: int, etage: int) {
        // Un mat se compte depuis cette position, et non depuis le début de la recherche.
        let vraie = if (note > MAT - 200) note + etage else if (note < 200 - MAT) note - etage else note;
        empreintes[place] = p.empreinte;
        notes[place] = c | vraie + INFINI << 20 | profondeur << 36 | genreDeNote << 44;
    }
    private method(int) duSouvenir(note: int, etage: int) {
        return if (note > MAT - 200) note - etage else if (note < 200 - MAT) note + etage else note;
    }

    // La suite à laquelle on s'attend après ce coup, d'après ce qui est retenu.
    method(int[]) suite(coup: int) {
        let coups = [coup];
        var joues = 0;
        if (p.joue(coup)) {
            joues++;
            while (joues < 8 && empreintes[p.empreinte & RETENUES - 1] == p.empreinte) {
                let c = notes[p.empreinte & RETENUES - 1] & 0xFFFFF;
                if (c == 0 || p.dejaVue() > 0 || !p.coupsPermis().contains(c) || !p.joue(c)) { break; }
                coups.push(c);
                joues++;
            }
        }
        for (let _ in 0..<joues) { p.reprends(); }
        return coups;
    }

    // Regarde un coup plus loin à chaque tour. `racines` : les coups permis, que le meilleur finit par mener.
    method(Avis) dePlusEnPlusLoin(racines: int[], reglage: Reglage, quoiDeNeuf: Channel<Avis>?) {
        var avis = Avis { coup: racines[0], suite: [racines[0]] };
        for (let profondeur in 1..reglage.profondeur) {
            var note = -INFINI;
            for (let i in 0..<racines.length) {
                let c = racines[i];
                var sienne = 0;
                if (i > 0) {                            // vaut-il mieux que le meilleur ?
                    sienne = noteDuCoup(c, note, note + 1, profondeur);
                    if (sienne > note && !estArrete) { sienne = noteDuCoup(c, note, INFINI, profondeur); }
                } else {                                // sa note est sans doute proche de celle d'avant : on ne cherche plus large que si elle ne l'est pas
                    if (profondeur >= 4) { sienne = noteDuCoup(c, avis.note - 30, avis.note + 30, profondeur); }
                    if (profondeur < 4 || abs(sienne - avis.note) >= 30) { sienne = noteDuCoup(c, -INFINI, INFINI, profondeur); }
                }
                if (estArrete) { break; }
                if (sienne <= note) { continue; }
                note = sienne;
                racines.removeAt(i);
                racines.insert(0, c);
                avis = avis with { coup: c, note: note, profondeur: profondeur };
            }
            avis = avis with { noeuds: noeuds };
            if (estArrete) { break; }
            avis = avis with { suite: suite(avis.coup) };
            if (quoiDeNeuf != null) { quoiDeNeuf.send(avis); }
            // Un mat ne deviendra pas meilleur, et le tour suivant prendrait plus de temps qu'il n'en reste.
            if (estUnMat(note) && profondeur > 2 * abs(coupsAvantLeMat(note)) || finAu - clock() < reglage.secondes * 0.45) { break; }
        }
        return if (avis.suite[0] == avis.coup) avis else avis with { suite: [avis.coup] };
    }
}

// Choisit un coup. `quoiDeNeuf` reçoit son avis chaque fois qu'il a regardé un coup plus loin. À lancer dans une tâche, que l'on peut arrêter avec cancel().
method(Avis) reflechis(p: Position, reglage: Reglage, quoiDeNeuf: Channel<Avis>?) {
    let permis = p.coupsPermis();
    if (permis.length == 0) { return Avis { }; }
    if (permis.length == 1) { return Avis { coup: permis[0], suite: permis }; }
    let c = Chercheur(p, clock() + reglage.secondes);
    return if (reglage.hasard > 0) auPetitBonheur(c, permis, reglage) else c.dePlusEnPlusLoin(permis, reglage, quoiDeNeuf);
}

// Un joueur qui apprend : il regarde peu, et se trompe un peu sur chaque coup.
private method(Avis) auPetitBonheur(chercheur: Chercheur, permis: int[], reglage: Reglage) {
    var avis = Avis { note: -2 * INFINI };
    for (let c in permis) {
        let note = chercheur.noteDuCoup(c, -INFINI, INFINI, reglage.profondeur);
        let ressentie = if (estUnMat(note)) note else note + random(0..reglage.hasard);
        if (ressentie > avis.note || avis.coup == 0) { avis = Avis { coup: c, note: ressentie, profondeur: reglage.profondeur, suite: [c] }; }
    }
    return avis with { noeuds: chercheur.noeuds };
}
