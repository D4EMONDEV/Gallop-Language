// Les débuts de partie connus, et leurs noms. L'ordinateur y pioche ses premiers coups : il ne joue donc pas toujours la même partie.
//
// Chaque ligne : le nom, les coups qui le lui donnent, puis une suite habituelle.
private let CONNUES = """
    Partie du pion roi : e4 e5
    Partie espagnole : e4 e5 Cf3 Cc6 Fb5 | a6 Fa4 Cf6 O-O Fe7 Te1 b5 Fb3 d6 c3 O-O h3
    Espagnole, défense berlinoise : e4 e5 Cf3 Cc6 Fb5 Cf6 | O-O Cxe4 d4 Cd6 Fxc6 dxc6 dxe5 Cf5
    Espagnole, variante d'échange : e4 e5 Cf3 Cc6 Fb5 a6 Fxc6 | dxc6 O-O f6 d4 exd4 Cxd4 c5
    Partie italienne : e4 e5 Cf3 Cc6 Fc4 | Fc5 c3 Cf6 d3 d6 O-O O-O Te1 a6
    Défense des deux cavaliers : e4 e5 Cf3 Cc6 Fc4 Cf6 | d3 Fe7 O-O O-O Te1 d6
    Gambit Evans : e4 e5 Cf3 Cc6 Fc4 Fc5 b4 | Fxb4 c3 Fa5 d4 exd4 O-O
    Partie écossaise : e4 e5 Cf3 Cc6 d4 | exd4 Cxd4 Cf6 Cxc6 bxc6 e5 De7 De2 Cd5
    Partie des quatre cavaliers : e4 e5 Cf3 Cc6 Cc3 Cf6 | Fb5 Fb4 O-O O-O d3 d6
    Défense russe : e4 e5 Cf3 Cf6 | Cxe5 d6 Cf3 Cxe4 d4 d5 Fd3 Cc6 O-O Fe7
    Défense Philidor : e4 e5 Cf3 d6 | d4 Cf6 Cc3 Cbd7 Fc4 Fe7 O-O O-O
    Partie viennoise : e4 e5 Cc3 | Cf6 f4 d5 fxe5 Cxe4 Cf3 Fe7
    Gambit du roi : e4 e5 f4 | exf4 Cf3 g5 h4 g4 Ce5 Cf6
    Défense sicilienne : e4 c5
    Sicilienne, variante Najdorf : e4 c5 Cf3 d6 d4 cxd4 Cxd4 Cf6 Cc3 a6 | Fe3 e5 Cb3 Fe6 f3 Fe7 Dd2 O-O
    Sicilienne, variante du dragon : e4 c5 Cf3 d6 d4 cxd4 Cxd4 Cf6 Cc3 g6 | Fe3 Fg7 f3 O-O Dd2 Cc6 Fc4 Fd7
    Sicilienne, variante Svechnikov : e4 c5 Cf3 Cc6 d4 cxd4 Cxd4 Cf6 Cc3 e5 | Cdb5 d6 Fg5 a6 Ca3 b5
    Sicilienne, variante Taïmanov : e4 c5 Cf3 e6 d4 cxd4 Cxd4 Cc6 | Cc3 Dc7 Fe3 a6 Dd2 Cf6
    Sicilienne, variante Alapin : e4 c5 c3 | d5 exd5 Dxd5 d4 Cf6 Cf3 e6 Fd3 Fe7
    Sicilienne fermée : e4 c5 Cc3 | Cc6 g3 g6 Fg2 Fg7 d3 d6
    Défense française : e4 e6 | d4 d5
    Française, variante Winawer : e4 e6 d4 d5 Cc3 Fb4 | e5 c5 a3 Fxc3 bxc3 Ce7
    Française, variante d'avance : e4 e6 d4 d5 e5 | c5 c3 Cc6 Cf3 Db6 a3 c4
    Française, variante classique : e4 e6 d4 d5 Cc3 Cf6 | Fg5 Fe7 e5 Cfd7 Fxe7 Dxe7 f4 O-O
    Française, variante d'échange : e4 e6 d4 d5 exd5 | exd5 Cf3 Cf6 Fd3 Fd6 O-O O-O
    Défense Caro-Kann : e4 c6 | d4 d5 Cc3 dxe4 Cxe4 Ff5 Cg3 Fg6 h4 h6 Cf3 Cd7
    Caro-Kann, variante d'avance : e4 c6 d4 d5 e5 | Ff5 Cf3 e6 Fe2 Cd7 O-O Ce7
    Défense scandinave : e4 d5 | exd5 Dxd5 Cc3 Da5 d4 Cf6 Cf3 c6 Fc4 Ff5
    Défense Pirc : e4 d6 | d4 Cf6 Cc3 g6 Cf3 Fg7 Fe2 O-O O-O c6
    Défense moderne : e4 g6 | d4 Fg7 Cc3 d6 Fe3 a6
    Défense Alekhine : e4 Cf6 | e5 Cd5 d4 d6 Cf3 Fg4 Fe2 e6
    Partie du pion dame : d4 d5
    Gambit dame : d4 d5 c4
    Gambit dame refusé : d4 d5 c4 e6 | Cc3 Cf6 Fg5 Fe7 e3 O-O Cf3 h6 Fh4 b6
    Gambit dame accepté : d4 d5 c4 dxc4 | Cf3 Cf6 e3 e6 Fxc4 c5 O-O a6
    Défense slave : d4 d5 c4 c6 | Cf3 Cf6 Cc3 dxc4 a4 Ff5 e3 e6 Fxc4 Fb4
    Défense semi-slave : d4 d5 c4 c6 Cf3 Cf6 Cc3 e6 | e3 Cbd7 Fd3 dxc4 Fxc4 b5
    Système de Londres : d4 d5 Ff4 | Cf6 e3 c5 c3 Cc6 Cd2 e6 Cgf3 Fd6
    Système de Londres : d4 Cf6 Ff4 | g6 Cf3 Fg7 e3 O-O Fe2 d6
    Attaque Trompowsky : d4 Cf6 Fg5 | Ce4 Ff4 d5 e3 c5
    Défense nimzo-indienne : d4 Cf6 c4 e6 Cc3 Fb4 | e3 O-O Fd3 d5 Cf3 c5 O-O Cc6
    Défense ouest-indienne : d4 Cf6 c4 e6 Cf3 b6 | g3 Fb7 Fg2 Fe7 O-O O-O Cc3 Ce4
    Partie catalane : d4 Cf6 c4 e6 g3 | d5 Fg2 Fe7 Cf3 O-O O-O dxc4 Dc2 a6
    Défense est-indienne : d4 Cf6 c4 g6 | Cc3 Fg7 e4 d6 Cf3 O-O Fe2 e5 O-O Cc6 d5 Ce7
    Défense Grünfeld : d4 Cf6 c4 g6 Cc3 d5 | cxd5 Cxd5 e4 Cxc3 bxc3 Fg7 Cf3 c5
    Défense Benoni : d4 Cf6 c4 c5 | d5 e6 Cc3 exd5 cxd5 d6 e4 g6 Cf3 Fg7
    Défense hollandaise : d4 f5 | g3 Cf6 Fg2 e6 Cf3 Fe7 O-O O-O c4 d6
    Partie anglaise : c4 | e5 Cc3 Cf6 Cf3 Cc6 g3 d5 cxd5 Cxd5
    Anglaise symétrique : c4 c5 | Cf3 Cf6 Cc3 Cc6 g3 g6 Fg2 Fg7
    Début Réti : Cf3 d5 c4 | e6 g3 Cf6 Fg2 Fe7 O-O O-O
    Attaque est-indienne : Cf3 d5 g3 | Cf6 Fg2 c6 O-O Ff5 d3 e6
    Début Larsen : b3 | e5 Fb2 Cc6 e3 d5 Fb5 Fd6
    Début Bird : f4 | d5 Cf3 Cf6 e3 g6 Fe2 Fg7
    """;

struct Ouverture { nom: string; coups: string[]; suite: string[]; }

method(Ouverture[]) lesOuvertures() {
    return CONNUES.trim().split('\n').map(l => {
        let deux = l.split(" : ");
        let coups = deux[1].split(" | ");
        return Ouverture { nom: deux[0], coups: coups[0].split(' '), suite: coups.slice(1, coups.length).map(s => s.split(' ')).flatten() };
    });
}

private method(bool) commencePar(coups: string[], debut: string[]) {
    if (coups.length < debut.length) { return false; }
    for (let i, c in debut) { if (coups[i] != c) { return false; } }
    return true;
}

// Le nom de cette partie, d'après ses coups en français : celui qui en compte le plus.
method(string?) nomDeLOuverture(connues: Ouverture[], coups: string[]) {
    let nus = coups.slice(0, min(coups.length, 20)).map(c => c.replace("+", ""));
    var trouvee: Ouverture? = null;
    for (let o in connues) { if (commencePar(nus, o.coups) && o.coups.length > (trouvee?.coups?.length ?? 0)) { trouvee = o; } }
    return trouvee?.nom;
}

// Un coup que l'on joue souvent ici, ou null si la partie est sortie des chemins connus.
method(string?) coupHabituel(connues: Ouverture[], coups: string[]) {
    let nus = coups.map(c => c.replace("+", ""));
    let possibles = connues.map(o => o.coups + o.suite).filter(tous => tous.length > nus.length && commencePar(tous, nus)).map(tous => tous[nus.length]);
    return if (possibles.length == 0) null else possibles.pick();
}
