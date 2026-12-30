// Dans un texte qui a des accents, le programme retient où il a cherché pour ne pas tout recompter : voir placeMark, dans runtime/engine/texts.gp. Ici,
// des textes s'allongent, se partagent, disparaissent et changent de tâche pendant que l'on y cherche, et chaque réponse est comparée à celle d'un
// tableau de caractères.
struct Paire { texte: string; lettres: char[]; }

let ALPHABET = ['a', 'b', ' ', 'é', 'à', 'ç', '€', '☺', '😀', '\n'];

method(Paire) invente(longueur: int) {
    var texte = "";
    let lettres: char[] = [];
    for (let _ in 1..longueur) { let c = ALPHABET.pick(); texte += c; lettres.push(c); }
    return Paire { texte: texte, lettres: lettres };
}

method(int) compare(p: Paire, essais: int) {
    var fautes = 0;
    if (p.texte.length != p.lettres.length) { fautes++; }
    for (let _ in 1..essais) {
        if (p.lettres.length == 0) { break; }
        let i = random(0..<p.lettres.length);
        if (p.texte[i] != p.lettres[i]) { fautes++; }
        let fin = random(i..p.lettres.length);
        if (p.texte.substring(i, fin) != p.lettres.slice(i, fin).map(c => "${c}").join("")) { fautes++; }
    }
    return fautes;
}

method(string) travaille(graine: int) {
    seedRandom(graine);
    let p = invente(200);
    let faux = compare(p, 20);
    return if (faux == 0) p.texte else "faux";
}

// Un texte où l'on a cherché s'allonge et change de place : l'ancienne sert aussitôt à un autre. Et il s'allonge d'un morceau dont personne n'a encore
// compté les lettres.
method(int) demenage() {
    var fautes = 0;
    for (let tour in 1..400) {
        let taille = random(20..60);
        let p = invente(taille);
        let source = invente(40);
        var texte = "" + p.texte;
        if (texte[taille - 1] != p.lettres.last()) { fautes++; }
        let debut = random(0..20);
        texte += source.texte.substring(debut, 40);
        let lettres = p.lettres + source.lettres.slice(debut, 40);
        let suivants = (1..4).map(_ => invente(taille));
        for (let q in suivants) { if (q.texte[taille - 2] != q.lettres[taille - 2]) { fautes++; } fautes += compare(q, 2); }
        fautes += compare(Paire { texte: texte, lettres: lettres }, 3);
    }
    return fautes;
}

// Ce que rend une tâche appartient ensuite au programme, pendant que le même fil en commence une autre.
method(string[]) plusieurs(graine: int) {
    seedRandom(graine);
    let textes: string[] = [];
    for (let _ in 1..12) {
        let p = invente(random(30..50));
        textes.push(if (compare(p, 2) == 0) p.texte else "faux");
    }
    return textes;
}

method main() {
    seedRandom(7);
    var fautes = 0;
    let tous: Paire[] = [];
    for (let tour in 1..3000) {
        match (random(1..8)) {
            1, 2 => { if (tous.length < 14) { tous.push(invente(random(0..120))); } }
            3 => { if (tous.length > 9) { tous.removeAt(random(0..<tous.length)); } }          // sa place servira à un autre
            4, 5 => {
                if (tous.length > 0) {
                    let i = random(0..<tous.length);
                    let plus = invente(random(0..12));
                    tous[i].texte += plus.texte;
                    tous[i].lettres.pushAll(plus.lettres);
                    fautes += compare(tous[i], 2);
                }
            }
            6 => {
                if (tous.length > 0) {          // l'original reste ce qu'il était
                    let p = tous.pick();
                    var copie = p.texte;
                    copie += "é";
                    fautes += compare(p, 2) + compare(Paire { texte: copie, lettres: p.lettres + ['é'] }, 2);
                }
            }
            else => for (let p in tous) { fautes += compare(p, 1); }
        }
    }
    println("un seul fil : ${fautes} faute(s)");
    println("des textes qui déménagent : ${demenage()} faute(s)");

    fautes = 0;
    for (let tour in 1..15) {
        let taches = (1..8).map(i => start(() => travaille(tour * 100 + i)));
        let textes = taches.map(t => t.wait());
        for (let i, texte in textes) {
            seedRandom(tour * 100 + i + 1);
            let attendu = invente(200);
            if (texte != attendu.texte) { fautes++; }
            fautes += compare(Paire { texte: texte, lettres: attendu.lettres }, 10);
        }
    }
    for (let tour in 1..20) {
        let taches = (1..200).map(i => start(() => plusieurs(tour * 1000 + i)));
        while (taches.length > 0) {
            for (let texte in taches.removeAt(0).wait()) { if (texte.length < 30 || texte[25] != texte.substring(25, 26)[0]) { fautes++; } }
        }
    }
    println("des tâches : ${fautes} faute(s)");

    // Deux longs textes que l'on parcourt ensemble, au milieu de beaucoup d'autres : sans marque, il faudrait des minutes.
    let long = repete("é€", 200000);
    let autre = repete("aé", 200000);
    let petits = (1..100).map(i => "élève numéro ${i}");
    var n = 0;
    for (let i in 0..<long.length) {
        if (long[i] == autre[i]) { n++; }
        if (petits[i % 100][9] == 'é') { n++; }
    }
    println(n);
}

method(string) repete(texte: string, fois: int) { return (1..fois).map(_ => texte).join(""); }
