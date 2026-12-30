// Les grands tableaux ne sont pas triés comme les petits : chaque tri est comparé à un tri fait à la main.
class Fiche { let cle: int; let rang: int; }
struct Mesure { valeur: double; rang: int; }
struct Mot { texte: string; rang: int; }

// Un tri simple, qui garde l'ordre de ce qui est égal.
method(T[]) aLaMain<T>(t: T[], avant: (T, T) => bool) {
    if (t.length < 2) { return t.slice(0, t.length); }
    let gauche = aLaMain<T>(t.slice(0, t.length / 2), avant);
    let droite = aLaMain<T>(t.slice(t.length / 2, t.length), avant);
    let tout: T[] = [];
    var i = 0;
    var j = 0;
    while (i < gauche.length || j < droite.length) {
        if (j == droite.length || i < gauche.length && !avant(droite[j], gauche[i])) { tout.push(gauche[i]); i++; }
        else { tout.push(droite[j]); j++; }
    }
    return tout;
}

method(int) grand() {
    return match (random(0..9)) {
        0 => -9223372036854775807 - 1;
        1 => 9223372036854775807;
        2 => 0;
        3 => random(-3..3);
        4 => wrap(random(0..255) * 72057594037927936) / 2;
        5 => -random(0..1000000);
        else => random(-4000000000000000000..4000000000000000000);
    };
}

method(double) reel() {
    return match (random(0..9)) {
        0 => 0.0;
        1 => -0.0;
        2 => 1.0 / 0.0;
        3 => -1.0 / 0.0;
        4 => double(random(-5..5));
        5 => random() * 1e300;
        6 => -random() * 1e-300;
        else => random() - 0.5;
    };
}

method(string) mot() {
    let debut = ["", "a", "abcdefgh", "abcdefgh\0", "é", "zèbre", "abcdefghi"][random(0..6)];
    var fin = "";
    for (let i in 1..random(0..4)) { fin += ['a', 'b', 'é', '😀', '\0', 'Z'][random(0..5)]; }
    return debut + fin;
}

method(bool) precede(a: string, b: string) {
    for (let i in 0..<min(a.length, b.length)) { if (a[i] != b[i]) { return a[i] < b[i]; } }
    return a.length < b.length;
}

method verifie(quoi: string, ok: bool) { if (!ok) { println("${quoi} : FAUX"); } }

method essaie(n: int) {
    let entiers: int[] = [];
    let reels: double[] = [];
    let mots: string[] = [];
    for (let i in 0..<n) { entiers.push(grand()); reels.push(reel()); mots.push(mot()); }

    let a = entiers.slice(0, n);
    a.sort();
    verifie("entiers ${n}", a == aLaMain(entiers, (x, y) => x < y));
    let b = reels.slice(0, n);
    b.sort();
    verifie("réels ${n}", "${b}" == "${aLaMain(reels, (x, y) => x < y)}");
    let c = mots.slice(0, n);
    c.sort();
    verifie("mots ${n}", c == aLaMain(mots, (x, y) => precede(x, y)));

    // Ce qui est égal garde son ordre.
    let fiches: Fiche[] = [];
    for (let i, e in entiers) { fiches.push(Fiche { cle: e % 50, rang: i }); }
    let f = fiches.slice(0, n);
    f.sortBy(x => x.cle);
    verifie("fiches ${n}", f.map(x => x.rang) == aLaMain(fiches, (x, y) => x.cle < y.cle).map(x => x.rang));
    let mesures: Mesure[] = [];
    for (let i, r in reels) { mesures.push(Mesure { valeur: round(r * 4) / 4.0, rang: i }); }
    let m = mesures.slice(0, n);
    m.sortBy(x => x.valeur);
    verifie("mesures ${n}", m.map(x => x.rang) == aLaMain(mesures, (x, y) => x.valeur < y.valeur).map(x => x.rang));
    let textes: Mot[] = [];
    for (let i, t in mots) { textes.push(Mot { texte: t, rang: i }); }
    let t = textes.slice(0, n);
    t.sortBy(x => x.texte);
    verifie("textes ${n}", t.map(x => x.rang) == aLaMain(textes, (x, y) => precede(x.texte, y.texte)).map(x => x.rang));

    // Déjà trié, et à l'envers.
    a.sort();
    verifie("déjà trié ${n}", a == aLaMain(entiers, (x, y) => x < y));
    a.reverse();
    a.sort();
    verifie("à l'envers ${n}", a == aLaMain(entiers, (x, y) => x < y));
}

method main() {
    seedRandom(7);
    for (let n in [0, 1, 2, 3, 20, 33, 511, 512, 513, 1000, 3000]) { essaie(n); }
    for (let i in 1..60) { essaie(random(0..700)); }

    // Des nombres qui ne diffèrent que par un seul chiffre, en base 256.
    for (let ecart in [1, 16, 128, 4096, 1099511627776, 72057594037927936]) {
        let t: int[] = [];
        for (let i in 0..<600) { t.push((i * 7 % 13 - 6) * ecart); }
        let trie = aLaMain(t, (x, y) => x < y);
        t.sort();
        verifie("écart ${ecart}", t == trie);
    }

    // Un « nan » n'est ni avant ni après : le tri se termine, et ne perd rien.
    let t: double[] = [];
    for (let i in 0..<1000) { t.push(if (i % 7 == 0) 0.0 / 0.0 else double(1000 - i)); }
    t.sort();
    println("${t.length} nombres, dont ${t.filter(x => x != x).length} nan");
    println("fini");
}
