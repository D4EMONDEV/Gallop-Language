// Un échiquier, et les règles du jeu : où va chaque pièce, et quel roi est attaqué.
//
// Une place est un nombre, seize par rangée dont huit seulement existent : a1 vaut 0, h1 vaut 7, a2 vaut 16 et h8 vaut 119. Une pièce qui sort de
// l'échiquier tombe donc sur une place où « place & 0x88 » n'est pas nul, d'un côté comme de l'autre : un seul test suffit.
//
// Une pièce est un nombre aussi : sa sorte, de 1 à 6, plus 8 si elle est noire. Un coup tient dans un int : voir coup().

let PION = 1;
let CAVALIER = 2;
let FOU = 3;
let TOUR = 4;
let DAME = 5;
let ROI = 6;

let BLANCS = 0;
let NOIRS = 1;

let PAS_DU_CAVALIER = [33, 31, 18, 14, -14, -18, -31, -33];
let PAS_DU_FOU = [17, 15, -15, -17];
let PAS_DE_LA_TOUR = [16, 1, -1, -16];
let PAS_DE_LA_DAME = [17, 16, 15, 1, -1, -15, -16, -17];      // et du roi

// Ce qu'un coup a de particulier.
let NORMAL = 0;
let DEUX_CASES = 1;
let EN_PASSANT = 2;
let ROQUE = 3;

let PETIT_ROQUE = 1;        // pour les Blancs ; quatre fois plus pour les Noirs
let GRAND_ROQUE = 2;

method(int) colonne(place: int) { return place & 7; }
method(int) rangee(place: int) { return place >> 4; }
method(int) placeEn(colonne: int, rangee: int) { return rangee << 4 | colonne; }

method(int) sorte(piece: int) { return piece & 7; }
method(int) camp(piece: int) { return piece >> 3; }
method(int) autre(camp: int) { return 1 - camp; }

// Un coup : d'où, jusqu'où, ce que devient un pion arrivé au bout, et sa particularité. Zéro n'est jamais un coup.
method(int) coup(de: int, vers: int, promotion: int, genre: int) { return de | vers << 7 | promotion << 14 | genre << 17; }
method(int) depart(c: int) { return c & 127; }
method(int) arrivee(c: int) { return c >> 7 & 127; }
method(int) promotion(c: int) { return c >> 14 & 7; }
method(int) genre(c: int) { return c >> 17; }

// Ce qu'une pièce apporte là où elle est : ses points, et sa part de l'empreinte de la position.
struct Apport { points: int; empreinte: int; }

// Ce qu'un coup efface, et qu'il faut remettre en le reprenant.
struct Souvenir { coup: int; prise: int; droits: int; enPassant: int; sansPrise: int; points: int; empreinte: int; pions: int; }

class Position {
    let cases: int[] = [0; 128].copy();             // la pièce de chaque place, ou 0
    let listes: int[] = [0; 32].copy();             // les places des pièces blanches, puis, à partir de 16, celles des noires ; le roi est la première
    let combien: int[] = [0, 0].copy();             // de pièces dans chaque camp
    let rangs: int[] = [0; 128].copy();             // le rang de chaque pièce dans ces listes
    let passe: Souvenir[] = [];
    var trait: int = BLANCS;                        // à qui de jouer
    var droits: int = 0;                            // les roques encore permis
    var enPassant: int = -1;                        // la place que vient de sauter un pion
    var sansPrise: int = 0;                         // demi-coups depuis la dernière prise ou le dernier coup de pion
    var numero: int = 1;                            // du coup, comme dans la notation : il augmente après les Noirs
    var points: int = 0;                            // des Blancs moins ceux des Noirs, en deux nombres : voir valeur.gp
    var empreinte: int = 0;                         // deux positions différentes n'ont pour ainsi dire jamais la même
    var pions: int = 0;                             // de même, pour les pions seulement
    private let apports: Apport[];                  // seize fois la place, plus la pièce

    constructor(apports: Apport[]) { this.apports = apports; }

    method(int) roi(camp: int) { return listes[camp << 4]; }
    method(bool) estEnEchec() { return estAttaquee(roi(trait), autre(trait)); }

    // --- Poser et retirer ---

    method pose(piece: int, place: int) {
        let c = camp(piece);
        var rang = c << 4 | combien[c];
        if (sorte(piece) == ROI && rang & 15 != 0) {            // le roi prend la première place, et son occupant la dernière
            let deplacee = listes[c << 4];
            listes[rang] = deplacee;
            rangs[deplacee] = rang;
            rang = c << 4;
        }
        cases[place] = piece;
        listes[rang] = place;
        rangs[place] = rang;
        combien[c]++;
        compte(piece, place, 1);
    }

    method retire(place: int) {
        let piece = cases[place];
        let c = camp(piece);
        combien[c]--;
        let derniere = listes[c << 4 | combien[c]];
        listes[rangs[place]] = derniere;
        rangs[derniere] = rangs[place];
        cases[place] = 0;
        compte(piece, place, -1);
    }

    private method deplace(de: int, vers: int) {
        let piece = cases[de];
        cases[de] = 0;
        cases[vers] = piece;
        rangs[vers] = rangs[de];
        listes[rangs[de]] = vers;
        compte(piece, de, -1);
        compte(piece, vers, 1);
    }

    private method compte(piece: int, place: int, signe: int) {
        let a = apports[place << 4 | piece];
        points += signe * a.points;
        empreinte ^= a.empreinte;
        if (sorte(piece) == PION) { pions ^= a.empreinte; }
    }

    // La part de l'empreinte qui ne vient d'aucune pièce : à qui de jouer, les roques, la prise en passant. Les places qui n'existent pas la donnent.
    method(int) partDuTrait() { return apports[8 << 4].empreinte; }
    method(int) partDesDroits(d: int) { return apports[9 << 4 | d].empreinte; }
    method(int) partEnPassant(place: int) { return if (place < 0) 0 else apports[10 << 4 | colonne(place)].empreinte; }

    // --- Jouer et reprendre ---

    // Joue ce coup. Faux, et rien n'a changé, s'il laisse son propre roi en échec.
    method(bool) joue(c: int) {
        let de = depart(c);
        let vers = arrivee(c);
        let piece = cases[de];
        let special = genre(c);
        let pris = if (special == EN_PASSANT) vers - avance(trait) else vers;
        let prise = cases[pris];
        passe.push(Souvenir { coup: c, prise: prise, droits: droits, enPassant: enPassant, sansPrise: sansPrise, points: points, empreinte: empreinte, pions: pions });
        empreinte ^= partEnPassant(enPassant) ^ partDuTrait();
        if (prise != 0) { retire(pris); }
        if (promotion(c) != 0) { retire(de); pose(promotion(c) | trait << 3, vers); }
        else { deplace(de, vers); }
        if (special == ROQUE) { if (vers > de) { deplace(de + 3, de + 1); } else { deplace(de - 4, de - 1); } }
        sansPrise = if (prise != 0 || sorte(piece) == PION) 0 else sansPrise + 1;
        enPassant = if (special == DEUX_CASES) vers - avance(trait) else -1;
        empreinte ^= partEnPassant(enPassant);
        if (droits != 0) {
            let reste = droits & gardes(de) & gardes(vers);
            if (reste != droits) { empreinte ^= partDesDroits(droits) ^ partDesDroits(reste); droits = reste; }
        }
        numero += trait;
        trait = autre(trait);
        if (!estAttaquee(roi(autre(trait)), trait)) { return true; }
        reprends();
        return false;
    }

    // Remet tout comme avant le dernier coup.
    method reprends() {
        let s = passe.pop();
        trait = autre(trait);
        numero -= trait;
        let de = depart(s.coup);
        let vers = arrivee(s.coup);
        if (promotion(s.coup) != 0) { retire(vers); pose(PION | trait << 3, de); }
        else { deplace(vers, de); }
        if (genre(s.coup) == ROQUE) { if (vers > de) { deplace(de + 1, de + 3); } else { deplace(de - 1, de - 4); } }
        if (s.prise != 0) { pose(s.prise, if (genre(s.coup) == EN_PASSANT) vers - avance(trait) else vers); }
        droits = s.droits;
        enPassant = s.enPassant;
        sansPrise = s.sansPrise;
        points = s.points;
        empreinte = s.empreinte;
        pions = s.pions;
    }

    // Laisse son tour. Ce n'est pas permis aux échecs, mais dit à l'ordinateur ce que l'adversaire menace.
    method passeSonTour() {
        passe.push(Souvenir { coup: 0, prise: 0, droits: droits, enPassant: enPassant, sansPrise: sansPrise, points: points, empreinte: empreinte, pions: pions });
        empreinte ^= partEnPassant(enPassant) ^ partDuTrait();
        enPassant = -1;
        sansPrise++;
        trait = autre(trait);
    }
    method reprendsSonTour() {
        let s = passe.pop();
        trait = autre(trait);
        enPassant = s.enPassant;
        sansPrise = s.sansPrise;
        empreinte = s.empreinte;
    }

    // --- Attaques ---

    // Une pièce de ce camp pourrait-elle prendre ici ?
    method(bool) estAttaquee(place: int, par: int) {
        if (estDefendueParUnPion(place, par)) { return true; }
        let couleur = par << 3;
        for (let pas in PAS_DU_CAVALIER) {
            let p = place + pas;
            if (p & 0x88 == 0 && cases[p] == (CAVALIER | couleur)) { return true; }
        }
        for (let pas in PAS_DE_LA_TOUR) {
            let vue = premiere(place, pas);
            if (vue == (TOUR | couleur) || vue == (DAME | couleur)) { return true; }
        }
        for (let pas in PAS_DU_FOU) {
            let vue = premiere(place, pas);
            if (vue == (FOU | couleur) || vue == (DAME | couleur)) { return true; }
        }
        let ecart = roi(par) - place;
        return abs(ecart) is 1 or 15 or 16 or 17;
    }

    method(bool) estDefendueParUnPion(place: int, par: int) {
        let bas = place - avance(par);
        let pion = PION | par << 3;
        return bas - 1 & 0x88 == 0 && cases[bas - 1] == pion || bas + 1 & 0x88 == 0 && cases[bas + 1] == pion;
    }

    // La première pièce que l'on rencontre en partant d'ici, ou 0.
    private method(int) premiere(place: int, pas: int) {
        var p = place + pas;
        while (p & 0x88 == 0) {
            if (cases[p] != 0) { return cases[p]; }
            p += pas;
        }
        return 0;
    }

    // --- Les coups ---

    // Ajoute à `coups` ceux de celui qui a le trait, sans regarder s'ils laissent son roi en échec : joue() le dira.
    method ajouteLesCoups(coups: int[], seulementLesPrises: bool) {
        let debut = trait << 4;
        for (let i in debut..<debut + combien[trait]) {
            let de = listes[i];
            match (sorte(cases[de])) {
                PION => pion(coups, de, seulementLesPrises);
                CAVALIER => { for (let pas in PAS_DU_CAVALIER) { vaEn(coups, de, de + pas, seulementLesPrises); } }
                FOU => { for (let pas in PAS_DU_FOU) { glisse(coups, de, pas, seulementLesPrises); } }
                TOUR => { for (let pas in PAS_DE_LA_TOUR) { glisse(coups, de, pas, seulementLesPrises); } }
                DAME => { for (let pas in PAS_DE_LA_DAME) { glisse(coups, de, pas, seulementLesPrises); } }
                else => {
                    for (let pas in PAS_DE_LA_DAME) { vaEn(coups, de, de + pas, seulementLesPrises); }
                    if (!seulementLesPrises) { roques(coups, de); }
                }
            }
        }
    }

    private method vaEn(coups: int[], de: int, vers: int, seulementLesPrises: bool) {
        if (vers & 0x88 != 0) { return; }
        let la = cases[vers];
        if (if (la == 0) !seulementLesPrises else camp(la) != trait) { coups.push(de | vers << 7); }
    }

    private method glisse(coups: int[], de: int, pas: int, seulementLesPrises: bool) {
        var vers = de + pas;
        while (vers & 0x88 == 0) {
            let la = cases[vers];
            if (la != 0) {
                if (camp(la) != trait) { coups.push(de | vers << 7); }
                return;
            }
            if (!seulementLesPrises) { coups.push(de | vers << 7); }
            vers += pas;
        }
    }

    private method pion(coups: int[], de: int, seulementLesPrises: bool) {
        let pas = avance(trait);
        let auBout = rangee(de) == (if (trait == BLANCS) 6 else 1);
        for (let cote in -1..1 by 2) {
            let vers = de + pas + cote;
            if (vers & 0x88 != 0) { continue; }
            if (cases[vers] != 0) { if (camp(cases[vers]) != trait) { pousse(coups, de, vers, auBout); } }
            else if (vers == enPassant) { coups.push(coup(de, vers, 0, EN_PASSANT)); }
        }
        if (cases[de + pas] != 0) { return; }
        if (auBout) { pousse(coups, de, de + pas, true); return; }
        if (seulementLesPrises) { return; }
        coups.push(de | de + pas << 7);
        if (rangee(de) == (if (trait == BLANCS) 1 else 6) && cases[de + 2 * pas] == 0) { coups.push(coup(de, de + 2 * pas, 0, DEUX_CASES)); }
    }
    private method pousse(coups: int[], de: int, vers: int, auBout: bool) {
        if (!auBout) { coups.push(de | vers << 7); return; }
        for (let p in DAME..CAVALIER by -1) { coups.push(coup(de, vers, p, NORMAL)); }
    }

    // Ni le roi ni la case qu'il traverse ne sont attaqués ; joue() regarde celle où il arrive.
    private method roques(coups: int[], de: int) {
        let siens = droits >> 2 * trait & 3;
        if (siens == 0 || estAttaquee(de, autre(trait))) { return; }
        if (siens & PETIT_ROQUE != 0 && cases[de + 1] == 0 && cases[de + 2] == 0 && !estAttaquee(de + 1, autre(trait))) {
            coups.push(coup(de, de + 2, 0, ROQUE));
        }
        if (siens & GRAND_ROQUE != 0 && cases[de - 1] == 0 && cases[de - 2] == 0 && cases[de - 3] == 0 && !estAttaquee(de - 1, autre(trait))) {
            coups.push(coup(de, de - 2, 0, ROQUE));
        }
    }

    // Tous les coups permis.
    method(int[]) coupsPermis() {
        let tous: int[] = [];
        ajouteLesCoups(tous, false);
        return tous.filter(c => estPermis(c));
    }
    private method(bool) estPermis(c: int) {
        if (!joue(c)) { return false; }
        reprends();
        return true;
    }

    // --- Parties nulles ---

    // Combien de fois cette position s'est déjà présentée. Une prise ou un coup de pion empêche tout retour : inutile de remonter plus loin.
    method(int) dejaVue() {
        var fois = 0;
        for (let i in 2..min(sansPrise, passe.length) by 2) { if (passe[passe.length - i].empreinte == empreinte) { fois++; } }
        return fois;
    }

    // Plus personne n'a de quoi faire mat : un roi seul contre un roi, avec au plus un cavalier ou un fou ; ou des fous qui vont tous sur la même couleur.
    method(bool) manqueDePieces() {
        var legeres = 0;
        var claires = 0;
        var sombres = 0;
        for (let c in 0..1) {
            for (let i in 1..<combien[c]) {
                let place = listes[c << 4 | i];
                let s = sorte(cases[place]);
                if (!(s is CAVALIER or FOU)) { return false; }
                legeres++;
                if (s == CAVALIER) { claires++; sombres++; } else if (estClaire(place)) { claires++; } else { sombres++; }
            }
        }
        return legeres <= 1 || claires == 0 || sombres == 0;
    }
}

method(bool) estClaire(place: int) { return (colonne(place) + rangee(place)) % 2 == 1; }

// Le pas d'un pion de ce camp.
method(int) avance(camp: int) { return 16 - 32 * camp; }

// Les roques qui restent permis après un coup qui part de cette place, ou qui y arrive.
private method(int) gardes(place: int) {
    return match (place) { 0 => 13; 4 => 12; 7 => 14; 112 => 7; 116 => 3; 119 => 11; else => 15; };
}

// Combien de suites de `profondeur` coups existent : les échecs ont des nombres connus, qui disent si les règles sont justes.
method(int) denombre(p: Position, profondeur: int) {
    if (profondeur == 0) { return 1; }
    let coups: int[] = [];
    p.ajouteLesCoups(coups, false);
    var total = 0;
    for (let c in coups) {
        if (!p.joue(c)) { continue; }
        total += if (profondeur == 1) 1 else denombre(p, profondeur - 1);
        p.reprends();
    }
    return total;
}
