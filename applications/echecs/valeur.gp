// Ce que vaut une position, en centièmes de pion : le jugement de l'ordinateur quand il cesse de regarder plus loin.
//
// Une pièce n'est pas bien placée au même endroit au milieu de la partie et à la fin : un roi se cache, puis s'avance. Tout se compte donc deux fois, et le
// résultat glisse de l'un à l'autre à mesure que les pièces disparaissent. Les deux nombres tiennent dans un seul int, pour s'additionner d'un coup : voir deux().
import position;

private let AU_MILIEU = [0, 88, 325, 335, 485, 1000, 0];
private let A_LA_FIN = [0, 112, 300, 322, 535, 975, 0];
private let PRESENCE = [0, 0, 1, 1, 2, 4, 0];               // des pièces : 24 au début de la partie, 0 quand il ne reste que des pions
private let TOUTES = 24;

// Le bonus de chaque case, vue du côté des Blancs : la première ligne est la huitième rangée.
private let PION_MILIEU = [
     0,   0,   0,   0,   0,   0,   0,   0,
    70,  80,  70,  80,  80,  70,  80,  70,
    15,  25,  35,  45,  45,  35,  25,  15,
     2,   8,  12,  26,  26,  12,   8,   2,
    -8,  -2,   8,  22,  22,   4,  -4, -10,
    -8,  -4,   0,   4,   4,  -6,   4,  -6,
    -8,   2,   0, -18, -18,  12,  10,  -8,
     0,   0,   0,   0,   0,   0,   0,   0
];
private let CAVALIER_MILIEU = [
   -90, -45, -30, -20, -20, -30, -45, -90,
   -40, -20,  20,  20,  20,  20, -20, -40,
   -20,  15,  30,  42,  42,  30,  15, -20,
    -8,  10,  24,  34,  34,  24,  10,  -8,
   -12,   5,  18,  22,  22,  18,   5, -12,
   -20,  -4,  12,  14,  14,  14,  -4, -20,
   -32, -20,  -6,   2,   2,  -6, -20, -32,
   -70, -24, -26, -18, -18, -26, -24, -70
];
private let FOU_MILIEU = [
   -25, -10, -20, -20, -20, -20, -10, -25,
   -20,   5,  -5,  -8,  -8,  -5,   5, -20,
    -5,  12,  20,  18,  18,  20,  12,  -5,
    -4,   8,  14,  26,  26,  14,   8,  -4,
    -4,  10,  12,  22,  22,  12,  10,  -4,
     2,  12,  12,  12,  12,  12,  12,   2,
     4,  16,   8,   4,   4,   8,  18,   4,
   -20,  -6, -14, -12, -12, -14,  -6, -20
];
private let TOUR_MILIEU = [
    12,  14,  14,  18,  18,  14,  14,  12,
    18,  22,  28,  30,  30,  28,  22,  18,
    -4,   6,   8,  12,  12,   8,   6,  -4,
   -14,  -4,   2,   8,   8,   2,  -4, -14,
   -20, -10,  -6,   0,   0,  -6, -10, -20,
   -24, -10,  -6,  -4,  -4,  -6, -10, -24,
   -24,  -8,  -6,   0,   0,  -2,  -8, -30,
    -8,  -4,   4,  12,  12,   6, -10, -12
];
private let DAME_MILIEU = [
   -15,   0,  10,  12,  12,  15,  15,  15,
   -15, -25,   0,   2,  -4,  20,  15,  20,
    -8,  -8,   4,  10,  16,  24,  22,  24,
   -14, -14,  -8,  -8,   0,   4,   0,   2,
    -6, -12,  -6,  -6,  -2,  -2,   2,  -2,
    -8,   2,  -4,  -2,  -2,   2,   8,   4,
   -16,  -4,   8,   4,   6,  10,  -2,  -4,
    -4,  -8,  -4,   8,  -6, -12, -16, -24
];
private let ROI_MILIEU = [
   -60, -50, -50, -60, -60, -50, -50, -60,
   -50, -40, -45, -55, -55, -45, -40, -50,
   -40, -40, -45, -55, -55, -45, -40, -40,
   -40, -40, -45, -55, -55, -45, -40, -40,
   -35, -30, -40, -50, -50, -40, -30, -35,
   -15, -10, -25, -40, -40, -25, -10, -15,
    12,  12,  -8, -30, -30,  -8,  12,  12,
    12,  30,  14, -20,   4, -10,  30,  14
];

private let PASSE_MILIEU = [0, 0, 4, 10, 24, 50, 85, 0];    // un pion que plus aucun pion adverse ne peut arrêter, d'après sa rangée
private let PASSE_FIN = [0, 8, 14, 30, 58, 100, 160, 0];

// Deux nombres dans un : celui du milieu de partie, puis celui de la fin.
private method(int) deux(milieu: int, fin: int) { return (milieu << 32) + fin; }
private method(int) partDuMilieu(p: int) { return p + (1 << 31) >> 32; }
private method(int) partDeLaFin(p: int) { return p << 32 >> 32; }

// Les 128 places de chaque pièce : ses points, positifs pour les Blancs, et sa part de l'empreinte.
method(Apport[]) lesApports() {
    var hasard = 0x2545F4914F6CDD1D;
    let suivant = () => {                   // une suite de nombres sans rapport entre eux, toujours la même
        hasard ^= hasard << 13;
        hasard ^= hasard >>> 7;
        hasard ^= hasard << 17;
        return hasard;
    };
    let tous: Apport[] = [];
    for (let place in 0..127) {
        for (let piece in 0..15) {
            let vraie = place & 0x88 == 0 && sorte(piece) >= PION && sorte(piece) <= ROI;
            let vue = if (camp(piece) == BLANCS) (7 - rangee(place)) * 8 + colonne(place) else rangee(place) * 8 + colonne(place);
            tous.push(Apport { points: if (!vraie) 0 else if (camp(piece) == BLANCS) merite(sorte(piece), vue) else -merite(sorte(piece), vue), empreinte: suivant() });
        }
    }
    return tous;
}

private method(int) merite(s: int, vue: int) {
    let x = vue % 8;
    let y = vue / 8;
    let centre = 3 - max(max(3 - x, x - 4), max(3 - y, y - 4));         // 3 au centre, 0 au bord
    let milieu = match (s) {
        PION => PION_MILIEU[vue]; CAVALIER => CAVALIER_MILIEU[vue]; FOU => FOU_MILIEU[vue];
        TOUR => TOUR_MILIEU[vue]; DAME => DAME_MILIEU[vue]; else => ROI_MILIEU[vue];
    };
    let fin = match (s) {
        PION => (6 - y) * (6 - y) * 2; CAVALIER => centre * 14 - 30; FOU => centre * 7 - 12;
        TOUR => if (y == 1) 10 else 0; DAME => centre * 12 - 14; else => centre * 20 - 34;
    };
    return deux(AU_MILIEU[s] + milieu, A_LA_FIN[s] + fin);
}

// Ce que l'on sait des pions d'une position : il change rarement d'un coup à l'autre, et se retient.
private struct Pions { empreinte: int = 0; points: int = 0; blancs: int = 0; noirs: int = 0; }
private let RETENUS = 4096;

// La même position revient sans cesse, par d'autres chemins : autant se souvenir de ce que l'on en a pensé.
private struct Jugee { empreinte: int = 0; note: int = 0; }
private let JUGEES = 1 << 16;

private let COLONNE_A = 0x0101010101010101;     // un bit par case : la première rangée dans les huit derniers

// Le rang d'une place parmi les 64 vraies.
private method(int) numeroDe(place: int) { return place + (place & 7) >> 1; }

class Juge {
    private let connus: Pions[] = [Pions { }; RETENUS].copy();
    private let jugees: Jugee[] = [Jugee { }; JUGEES].copy();
    private let autours: int[] = [];            // pour chaque case d'un roi, elle et ses voisines, un bit chacune

    constructor() {
        for (let i in 0..63) {
            var bits = 1 << i;
            let place = placeEn(i % 8, i / 8);
            for (let pas in PAS_DE_LA_DAME) { if (place + pas & 0x88 == 0) { bits |= 1 << numeroDe(place + pas); } }
            autours.push(bits);
        }
    }

    // Positif si celui qui a le trait est mieux.
    method(int) valeur(p: Position) {
        let rang = p.empreinte >>> 1 & JUGEES - 1;
        if (jugees[rang].empreinte != p.empreinte) { jugees[rang] = Jugee { empreinte: p.empreinte, note: juge(p) }; }
        return jugees[rang].note;
    }

    private method(int) juge(p: Position) {
        let pions = lesPions(p);
        var total = p.points + pions.points;
        var presence = 0;
        for (let c in 0..1) {
            var siens = 0;
            var danger = 0;                 // autour du roi adverse
            var assaillants = 0;
            var fous = 0;
            let autour = autours[numeroDe(p.roi(autre(c)))];
            let aLui = if (c == BLANCS) pions.blancs else pions.noirs;
            let aLAutre = if (c == BLANCS) pions.noirs else pions.blancs;
            for (let i in (c << 4) + 1..<(c << 4) + p.combien[c]) {
                let place = p.listes[i];
                let s = sorte(p.cases[place]);
                if (s == PION) { continue; }
                presence += PRESENCE[s];
                var libres = 0;
                var pres = 0;
                match (s) {
                    CAVALIER => {
                        for (let pas in PAS_DU_CAVALIER) {
                            let vers = place + pas;
                            if (vers & 0x88 != 0) { continue; }
                            if (p.cases[vers] == 0 || camp(p.cases[vers]) != c) { libres++; }
                            if (autour >>> numeroDe(vers) & 1 != 0) { pres++; }
                        }
                        siens += deux(5 * libres - 20, 4 * libres - 16);
                    }
                    FOU => {
                        fous++;
                        for (let pas in PAS_DU_FOU) { let vu = regarde(p, place, pas, c, autour); libres += vu & 15; pres += vu >> 4; }
                        siens += deux(5 * libres - 30, 5 * libres - 30);
                    }
                    TOUR => {
                        for (let pas in PAS_DE_LA_TOUR) { let vu = regarde(p, place, pas, c, autour); libres += vu & 15; pres += vu >> 4; }
                        siens += deux(2 * libres - 12, 4 * libres - 26);
                        let file = COLONNE_A << colonne(place);
                        if (aLui & file == 0) { siens += if (aLAutre & file == 0) deux(28, 12) else deux(12, 8); }
                    }
                    else => {
                        for (let pas in PAS_DE_LA_DAME) { let vu = regarde(p, place, pas, c, autour); libres += vu & 15; pres += vu >> 4; }
                        siens += deux(libres - 12, 3 * libres - 36);
                    }
                }
                if (pres > 0) { assaillants++; danger += pres * (if (s == DAME) 5 else if (s == TOUR) 3 else 2); }
            }
            if (fous >= 2) { siens += deux(28, 48); }
            if (assaillants >= 2) { siens += deux(min(danger * danger / 3 + danger * 2, 420), 0); }
            siens -= abri(p.roi(c), aLui, aLAutre, c);
            total += if (c == BLANCS) siens else -siens;
        }
        let part = min(presence, TOUTES);
        var note = (partDuMilieu(total) * part + partDeLaFin(total) * (TOUTES - part)) / TOUTES;
        // Sans pion, une petite avance ne suffit pas à gagner.
        if (note > 0 && pions.blancs == 0 && presence <= 8 && note < 450) { note /= 4; }
        if (note < 0 && pions.noirs == 0 && presence <= 8 && note > -450) { note /= 4; }
        return (if (p.trait == BLANCS) note else -note) + 10;
    }

    // Les cases qu'une pièce voit dans cette direction, et, seize fois, celles qui touchent le roi adverse.
    private method(int) regarde(p: Position, place: int, pas: int, c: int, autour: int) {
        var vu = 0;
        var vers = place + pas;
        while (vers & 0x88 == 0) {
            vu += (autour >>> numeroDe(vers) & 1) << 4;
            let la = p.cases[vers];
            if (la != 0) { return if (camp(la) != c) vu + 1 else vu; }
            vu++;
            vers += pas;
        }
        return vu;
    }

    // Ce que risque un roi dont les pions ne sont plus devant lui.
    private method(int) abri(roi: int, aLui: int, aLAutre: int, c: int) {
        var manque = 0;
        for (let cote in -1..1) {
            let x = colonne(roi) + cote;
            if (x < 0 || x > 7) { continue; }
            let file = COLONNE_A << x;
            if (aLui & file == 0) { manque += if (aLAutre & file == 0) 34 else 24; continue; }
            let devant = rangee(roi) + 1 - 2 * c;
            if (devant < 0 || devant > 7) { continue; }
            if (aLui & 1 << devant * 8 + x != 0) { continue; }
            let plusLoin = devant + 1 - 2 * c;
            manque += if (plusLoin >= 0 && plusLoin <= 7 && aLui & 1 << plusLoin * 8 + x != 0) 8 else 18;
        }
        return deux(manque, 0);
    }

    // --- Pions ---

    private method(Pions) lesPions(p: Position) {
        let rang = p.pions & RETENUS - 1;
        if (connus[rang].empreinte == p.pions && p.pions != 0) { return connus[rang]; }
        var blancs = 0;
        var noirs = 0;
        for (let c in 0..1) {
            for (let i in (c << 4) + 1..<(c << 4) + p.combien[c]) {
                let place = p.listes[i];
                if (sorte(p.cases[place]) != PION) { continue; }
                let bit = 1 << rangee(place) * 8 + colonne(place);
                if (c == BLANCS) { blancs |= bit; } else { noirs |= bit; }
            }
        }
        let neufs = Pions { empreinte: p.pions, points: structure(blancs, noirs, BLANCS) - structure(noirs, blancs, NOIRS), blancs: blancs, noirs: noirs };
        connus[rang] = neufs;
        return neufs;
    }

    private method(int) structure(siens: int, autres: int, c: int) {
        var points = 0;
        for (let x in 0..7) {
            let file = COLONNE_A << x;
            if (siens & file == 0) { continue; }
            let voisines = (if (x > 0) file >>> 1 else 0) | (if (x < 7) file << 1 else 0);
            let seul = siens & voisines == 0;
            var combien = 0;
            for (let y in 1..6) {
                if (siens & 1 << y * 8 + x == 0) { continue; }
                combien++;
                if (seul) { points -= deux(12, 14); }
                let devant = if (c == BLANCS) -1 << 8 * (y + 1) else (1 << 8 * y) - 1;
                if (autres & (file | voisines) & devant == 0 && siens & file & devant == 0) {
                    let avancee = if (c == BLANCS) y else 7 - y;
                    points += deux(PASSE_MILIEU[avancee], PASSE_FIN[avancee]);
                    // Deux côte à côte se protègent en avançant : près du but, ils valent une tour.
                    if (siens & voisines & 0xFF << 8 * y != 0) { points += deux(PASSE_MILIEU[avancee] / 2, PASSE_FIN[avancee] / 2 + (if (avancee >= 5) 40 else 0)); }
                }
                let soutien = if (c == BLANCS) y - 1 else y + 1;
                if (siens & voisines & (0xFF << 8 * soutien | 0xFF << 8 * y) != 0) { points += deux(6, 6); }
            }
            if (combien > 1) { points -= deux(10 * (combien - 1), 22 * (combien - 1)); }
        }
        return points;
    }
}
