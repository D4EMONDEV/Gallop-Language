// Les coups et les positions en toutes lettres : la notation française (« Cf3 »), celle des fichiers .pgn, en anglais (« Nf3 »), et les positions FEN.
import position;
import valeur;

let FRANCAIS = "PCFTDR";
let ANGLAIS = "PNBRQK";

let POSITION_DE_DEPART = "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1";

method(string) nomDeLaPlace(place: int) { return "${char(int('a') + colonne(place))}${rangee(place) + 1}"; }
method(int?) placeNommee(nom: string) {
    if (nom.length != 2 || nom[0] < 'a' || nom[0] > 'h' || nom[1] < '1' || nom[1] > '8') { return null; }
    return placeEn(int(nom[0]) - int('a'), int(nom[1]) - int('1'));
}

// --- Positions ---

// Une position écrite en FEN, comme celle du départ. null si elle est mal écrite, ou impossible : il faut un roi de chaque côté, et celui qui vient de jouer ne
// peut pas avoir laissé le sien en échec.
method(Position?) lisLaPosition(texte: string) {
    let mots = texte.trim().split(' ').filter(m => m != "");
    if (mots.length < 2) { return null; }
    let p = Position(lesApports());
    var x = 0;
    var y = 7;
    for (let c in mots[0]) {
        if (c == '/') {
            if (x != 8 || y == 0) { return null; }
            x = 0;
            y--;
        } else if (c >= '1' && c <= '8') { x += int(c) - int('0'); }
        else {
            let s = ANGLAIS.indexOf("${c}".toUpper()) ?? return null;
            if (x > 7 || p.combien[if (c >= 'a') NOIRS else BLANCS] == 16 || s + 1 == PION && y is 0 or 7) { return null; }
            p.pose(s + 1 | (if (c >= 'a') 8 else 0), placeEn(x, y));
            x++;
        }
        if (x > 8) { return null; }
    }
    if (x != 8 || y != 0) { return null; }
    let rois = (0..127).filter(i => sorte(p.cases[i]) == ROI);
    if (rois.length != 2 || p.combien[BLANCS] == 0 || p.combien[NOIRS] == 0 || camp(p.cases[rois[0]]) == camp(p.cases[rois[1]])) { return null; }
    if (!(mots[1] is "w" or "b")) { return null; }
    if (mots[1] == "b") { p.trait = NOIRS; p.empreinte ^= p.partDuTrait(); }
    // Un roque annoncé ne vaut que si le roi et la tour sont encore à leur place.
    for (let i, c in "KQkq") {
        let roi = if (i < 2) 4 else 116;
        let couleur = if (i < 2) 0 else 8;
        if (mots.length > 2 && mots[2].contains(c) && p.cases[roi] == (ROI | couleur) && p.cases[if (i % 2 == 0) roi + 3 else roi - 4] == (TOUR | couleur)) { p.droits |= 1 << i; }
    }
    p.empreinte ^= p.partDesDroits(p.droits);
    if (mots.length > 3 && let place = placeNommee(mots[3])) {
        let saute = place + avance(autre(p.trait));
        if (rangee(place) == (if (p.trait == BLANCS) 5 else 2) && p.cases[place] == 0 && p.cases[saute] == (PION | autre(p.trait) << 3)) { p.enPassant = place; }
    }
    p.empreinte ^= p.partEnPassant(p.enPassant);
    if (mots.length > 4) { p.sansPrise = max(0, mots[4].toInt() ?? 0); }
    if (mots.length > 5) { p.numero = max(1, mots[5].toInt() ?? 1); }
    return if (p.estAttaquee(p.roi(autre(p.trait)), p.trait)) null else p;
}

method(string) ecrisLaPosition(p: Position) {
    var texte = "";
    for (let y in 7..0 by -1) {
        var vides = 0;
        for (let x in 0..7) {
            let piece = p.cases[placeEn(x, y)];
            if (piece == 0) { vides++; continue; }
            if (vides > 0) { texte += "${vides}"; vides = 0; }
            let lettre = "${ANGLAIS[sorte(piece) - 1]}";
            texte += if (camp(piece) == BLANCS) lettre else lettre.toLower();
        }
        if (vides > 0) { texte += "${vides}"; }
        if (y > 0) { texte += "/"; }
    }
    var roques = "";
    for (let i, c in "KQkq") { if (p.droits >> i & 1 != 0) { roques += c; } }
    return "${texte} ${if (p.trait == BLANCS) "w" else "b"} ${if (roques == "") "-" else roques} ${if (p.enPassant < 0) "-" else nomDeLaPlace(p.enPassant)} ${p.sansPrise} ${p.numero}";
}

// --- Coups ---

// Ce coup, avant de le jouer : « Cf3 », « exd5 », « Tad1 », « O-O », « e8=D+ », « Dh7# ».
method(string) ecrisLeCoup(p: Position, c: int, lettres: string) {
    let de = depart(c);
    let vers = arrivee(c);
    let s = sorte(p.cases[de]);
    var texte = "";
    if (genre(c) == ROQUE) { texte = if (vers > de) "O-O" else "O-O-O"; }
    else {
        let prend = p.cases[vers] != 0 || genre(c) == EN_PASSANT;
        if (s == PION) { if (prend) { texte = "${nomDeLaPlace(de)[0]}"; } }
        else {
            texte = "${lettres[s - 1]}";
            // Une autre pièce semblable peut y aller : sa colonne les distingue, sinon sa rangée, sinon les deux.
            let rivales = p.coupsPermis().filter(r => arrivee(r) == vers && depart(r) != de && p.cases[depart(r)] == p.cases[de]).map(r => depart(r));
            let memeColonne = rivales.any(r => colonne(r) == colonne(de));
            let memeRangee = rivales.any(r => rangee(r) == rangee(de));
            if (rivales.length > 0 && (!memeColonne || memeRangee)) { texte += nomDeLaPlace(de)[0]; }
            if (memeColonne) { texte += nomDeLaPlace(de)[1]; }
        }
        if (prend) { texte += "x"; }
        texte += nomDeLaPlace(vers);
        if (promotion(c) != 0) { texte += "=${lettres[promotion(c) - 1]}"; }
    }
    if (!p.joue(c)) { return texte; }
    if (p.estEnEchec()) { texte += if (p.coupsPermis().length == 0) "#" else "+"; }
    p.reprends();
    return texte;
}

// Le coup que veut dire ce texte, ou null si aucun coup permis ne s'écrit ainsi. Les signes « + », « x », « ! » et « ? » ne comptent pas.
method(int?) lisLeCoup(p: Position, texte: string, lettres: string) {
    let nu = (t: string) => t.filter(c => !(c is '+' or '#' or 'x' or '!' or '?' or '=' or ' ')).replace("0", "O");
    let voulu = nu(texte);
    let permis = p.coupsPermis();
    for (let c in permis) { if (nu(ecrisLeCoup(p, c, lettres)) == voulu) { return c; } }
    // Quelqu'un a pu en dire plus qu'il ne faut, comme « Cg1f3 ».
    let trouves = permis.filter(c => {
        let s = sorte(p.cases[depart(c)]);
        return "${if (s == PION) "" else "${lettres[s - 1]}"}${nomDeLaPlace(depart(c))}${nomDeLaPlace(arrivee(c))}${if (promotion(c) == 0) "" else "${lettres[promotion(c) - 1]}"}" == voulu;
    });
    return if (trouves.length == 1) trouves[0] else null;
}

// Un coup par ses deux cases, comme « e2e4 » ou « e7e8D » : c'est ainsi que la partie se garde.
method(string) enCases(c: int) { return nomDeLaPlace(depart(c)) + nomDeLaPlace(arrivee(c)) + (if (promotion(c) == 0) "" else "${FRANCAIS[promotion(c) - 1]}"); }
method(int?) lisLesCases(p: Position, texte: string) { return p.coupsPermis().find(c => enCases(c) == texte); }
