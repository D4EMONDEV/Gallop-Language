// Un mois de calendrier, avec des constantes et des colonnes alignées : gallop run examples/calendrier.gp 2 2028

let JOURS: string[7] = ["lu", "ma", "me", "je", "ve", "sa", "di"];
let MOIS: string[12] = ["janvier", "février", "mars", "avril", "mai", "juin", "juillet", "août", "septembre",
    "octobre", "novembre", "décembre"];
let LONGUEURS: int[12] = [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31];
let FEVRIER = 2;

let CASE = 2;                               // deux chiffres
let LARGEUR = JOURS.length * (CASE + 1) - 1;
let SEMAINES = 6;                           // un mois en touche au plus six

struct Page {
    jours: int[SEMAINES][JOURS_PAR_SEMAINE] = [[0; JOURS_PAR_SEMAINE]; SEMAINES];   // 0 : case vide

    method remplit(premier: int, longueur: int) {
        for (let jour in 1..longueur) {
            let rang = premier + jour - 1;
            jours[rang / JOURS_PAR_SEMAINE][rang % JOURS_PAR_SEMAINE] = jour;
        }
    }
}

let JOURS_PAR_SEMAINE = JOURS.length;       // l'ordre des déclarations ne compte pas

method(bool) estBissextile(annee: int) {
    return annee % 4 == 0 && annee % 100 != 0 || annee % 400 == 0;
}

method(int) longueur(mois: int, annee: int) {
    return match (mois) {
        FEVRIER => if (estBissextile(annee)) 29 else 28;
        else => LONGUEURS[mois - 1];
    };
}

// Le rang du premier jour du mois dans la semaine, 0 pour lundi. Le 1er janvier de l'an 1 était un lundi.
method(int) premierJour(mois: int, annee: int) {
    let avant = annee - 1;
    var jours = avant * 365 + avant / 4 - avant / 100 + avant / 400;
    for (let m in 1..<mois) { jours += longueur(m, annee); }
    return jours % JOURS_PAR_SEMAINE;
}

method affiche(mois: int, annee: int) {
    println("${MOIS[mois - 1]} ${annee}".alignCenter(LARGEUR));
    println(JOURS.join(" "));
    var page = Page { };
    page.remplit(premierJour(mois, annee), longueur(mois, annee));
    for (let semaine in page.jours) {
        if (semaine.all(jour => jour == 0)) { continue; }
        println(semaine.map(jour => (if (jour == 0) "" else "${jour}").alignRight(CASE)).join(" "));
    }
}

method(int) main(args: string[]) {
    let mois = if (args.length > 0) args[0].toInt() else 12;
    let annee = if (args.length > 1) args[1].toInt() else 2026;
    if (mois == null || annee == null || mois < 1 || mois > MOIS.length || annee < 1) {
        eprintln("usage : calendrier [mois de 1 à ${MOIS.length}] [année]");
        return 1;
    }
    affiche(mois, annee);
    return 0;
}
