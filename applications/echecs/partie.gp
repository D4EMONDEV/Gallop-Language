// Une partie : ses coups, sa fin, ce que l'on en garde, et les fichiers .pgn que lisent les autres programmes d'échecs.
import cerveau;
import notation;
import position;

// --- Niveaux ---

struct Niveau { nom: string; reglage: Reglage; ouvertures: bool; }

method(Niveau[]) lesNiveaux() {
    return [
        Niveau { nom: "Débutant", reglage: Reglage { profondeur: 1, hasard: 250 }, ouvertures: false },
        Niveau { nom: "Facile", reglage: Reglage { profondeur: 2, hasard: 120 }, ouvertures: false },
        Niveau { nom: "Moyen", reglage: Reglage { profondeur: 3, hasard: 60 }, ouvertures: true },
        Niveau { nom: "Bon", reglage: Reglage { profondeur: 5, hasard: 20 }, ouvertures: true },
        Niveau { nom: "Fort", reglage: Reglage { secondes: 0.5 }, ouvertures: true },
        Niveau { nom: "Très fort", reglage: Reglage { secondes: 2.0 }, ouvertures: true },
        Niveau { nom: "Maître", reglage: Reglage { secondes: 8.0 }, ouvertures: true },
    ];
}

// --- La partie ---

enum Fin { Mat(gagnant: int), Abandon(gagnant: int), Pat, Repetition, CinquanteCoups, Pieces }

class Partie {
    let depart: string;
    let position: Position;                     // après le dernier coup
    let coups: int[] = [];
    let noms: string[] = [];                    // les mêmes, en français
    var abandon: int? = null;                   // le camp qui a renoncé

    // `depart` est une position que lisLaPosition accepte.
    constructor(depart: string) {
        this.depart = depart;
        position = lisLaPosition(depart)!;
    }

    method joue(c: int) {
        let nom = ecrisLeCoup(position, c, FRANCAIS);
        if (!position.joue(c)) { return; }
        coups.push(c);
        noms.push(nom);
    }
    method reprends() {
        position.reprends();
        coups.pop();
        noms.pop();
        abandon = null;
    }

    method(Fin?) fin() {
        if (let perdant = abandon) { return Fin.Abandon(autre(perdant)); }
        if (position.coupsPermis().length == 0) { return if (position.estEnEchec()) Fin.Mat(autre(position.trait)) else Fin.Pat; }
        if (position.dejaVue() >= 2) { return Fin.Repetition; }
        if (position.sansPrise >= 100) { return Fin.CinquanteCoups; }
        return if (position.manqueDePieces()) Fin.Pieces else null;
    }

    // Ce qu'elle était après ce nombre de coups.
    method(Position) positionApres(nombre: int) {
        let p = lisLaPosition(depart)!;
        for (let c in coups.slice(0, nombre)) { p.joue(c); }
        return p;
    }

    // Le numéro du coup de ce rang, et s'il est aux Blancs.
    method(bool) estAuxBlancs(rang: int) { return (rang % 2 == 0) == premierTraitBlanc(); }
    method(int) numero(rang: int) { return premierNumero() + (rang + (if (premierTraitBlanc()) 0 else 1)) / 2; }
    private method(bool) premierTraitBlanc() { return (coups.length % 2 == 0) == (position.trait == BLANCS); }
    private method(int) premierNumero() { return position.numero - (coups.length + (if (premierTraitBlanc()) 0 else 1)) / 2; }
}

// Le camp qui gagne, ou null si personne.
method(int?) gagnant(f: Fin) { return match (f) { Mat(g) => g; Abandon(g) => g; else => null; }; }

// Comme dans un fichier .pgn : « 1-0 », « 0-1 », « 1/2-1/2 », ou « * » si elle n'est pas finie.
method(string) resultat(f: Fin?) {
    if (f == null) { return "*"; }
    let g = gagnant(f) ?? return "1/2-1/2";
    return if (g == BLANCS) "1-0" else "0-1";
}

method(string) pourquoi(f: Fin) {
    return match (f) {
        Mat(_) => "Échec et mat";
        Abandon(g) => if (g == BLANCS) "Les Noirs abandonnent" else "Les Blancs abandonnent";
        Pat => "Pat";
        Repetition => "Trois fois la même position";
        CinquanteCoups => "Cinquante coups sans prise";
        Pieces => "Plus assez de pièces pour un mat";
    };
}

// --- Fichiers .pgn ---

method(string) ecrisLePgn(partie: Partie, blancs: string, noirs: string, jour: DateTime) {
    var texte = "[Event \"Mes échecs\"]\n[Site \"?\"]\n[Date \"${jour.year}.${deuxChiffres(jour.month)}.${deuxChiffres(jour.day)}\"]\n[Round \"-\"]\n";
    let fin = resultat(partie.fin());
    texte += "[White \"${blancs}\"]\n[Black \"${noirs}\"]\n[Result \"${fin}\"]\n";
    if (partie.depart != POSITION_DE_DEPART) { texte += "[SetUp \"1\"]\n[FEN \"${partie.depart}\"]\n"; }
    let mots: string[] = [];
    let p = partie.positionApres(0);
    for (let i, c in partie.coups) {
        if (partie.estAuxBlancs(i)) { mots.push("${partie.numero(i)}."); } else if (i == 0) { mots.push("${partie.numero(i)}..."); }
        mots.push(ecrisLeCoup(p, c, ANGLAIS));
        p.joue(c);
    }
    mots.push(fin);
    // Pas plus de 80 lettres par ligne : c'est ce que demande ce format.
    var ligne = "";
    texte += "\n";
    for (let m in mots) {
        if (ligne.length + m.length > 78) { texte += ligne.trim() + "\n"; ligne = ""; }
        ligne += m + " ";
    }
    return texte + ligne.trim() + "\n";
}
private method(string) deuxChiffres(n: int) { return if (n < 10) "0${n}" else "${n}"; }

exception PartieIllisible { message: string; }

// La première partie d'un fichier .pgn. Ses commentaires et ses variantes ne sont pas gardés.
method(Partie) lisLePgn(texte: string) {
    var depart = POSITION_DE_DEPART;
    var reste = "";
    var aCommence = false;
    for (let l in texte.split('\n')) {
        let ligne = l.trim();
        if (ligne.startsWith("[") && ligne.endsWith("]")) {
            if (aCommence) { break; }                       // la partie suivante
            if (ligne.startsWith("[FEN \"")) { depart = ligne.substring(6, ligne.length - 2); }
            continue;
        }
        if (ligne != "") { aCommence = true; }
        reste += (if (ligne.contains(";")) ligne.substring(0, ligne.indexOf(";")!) else ligne) + " ";
    }
    if (lisLaPosition(depart) == null) { throw PartieIllisible { message: "La position de départ est impossible : ${depart}" }; }
    let partie = Partie(depart);
    for (let mot in sansNotes(reste).replace(".", ". ").split(' ')) {
        if (mot == "" || mot.endsWith(".") || mot.startsWith("$")) { continue; }
        if (mot is "*" or "1-0" or "0-1" or "1/2-1/2") { break; }
        let c = lisLeCoup(partie.position, mot, ANGLAIS) ?? lisLeCoup(partie.position, mot, FRANCAIS)
            ?? { throw PartieIllisible { message: "Au coup ${partie.position.numero}, « ${mot} » n'est pas un coup possible." }; };
        partie.joue(c);
    }
    if (partie.coups.length == 0 && !aCommence) { throw PartieIllisible { message: "Ce fichier ne contient aucune partie." }; }
    return partie;
}

// Sans ce qui est entre accolades ou entre parenthèses, même les unes dans les autres.
private method(string) sansNotes(texte: string) {
    var propre = "";
    var dansUneNote = false;
    var variantes = 0;
    for (let c in texte) {
        if (dansUneNote) { dansUneNote = c != '}'; continue; }
        if (c == '{') { dansUneNote = true; continue; }
        if (c == '(') { variantes++; continue; }
        if (c == ')') { variantes = max(0, variantes - 1); continue; }
        if (variantes == 0) { propre += c; }
    }
    return propre;
}
