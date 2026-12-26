// Un dictionnaire et deux tableaux qui suivent les mêmes ordres, tirés au hasard, doivent toujours dire la même chose.
struct Case { x: int; y: int; }

method essaie<K>(quoi: string, cle: (int) => K, etendue: int, tours: int) {
    let d: int[K] = [];
    let cles: K[] = [];
    let valeurs: int[] = [];
    for (let tour in 1..tours) {
        let k = cle(random(0..<etendue));
        let i = cles.indexOf(k);
        match (random(0..9)) {
            0..4 => {
                d[k] = tour;
                if (i == null) { cles.push(k); valeurs.push(tour); } else { valeurs[i] = tour; }
            }
            5..7 => {
                d.remove(k);
                if (i != null) { cles.removeAt(i); valeurs.removeAt(i); }
            }
            8 => {
                let v = d[k];
                if (if (i == null) v != null else (v ?? -1) != valeurs[i]) { println("${quoi} : valeur fausse au tour ${tour}"); }
            }
            else => { if (random(0..400) == 0) { d.clear(); cles.clear(); valeurs.clear(); } }
        }
        if (d.length != cles.length) { println("${quoi} : longueur fausse au tour ${tour}"); return; }
        if (tour % 97 == 0) {
            if (d.keys() != cles || d.values() != valeurs) { println("${quoi} : contenu faux au tour ${tour}"); return; }
            var rang = 0;
            for (let c, v in d) { if (c != cles[rang] || v != valeurs[rang]) { println("${quoi} : parcours faux"); } rang++; }
        }
    }
    println("${quoi} : ${d.length} à la fin");
}

method main() {
    seedRandom(11);
    essaie<int>("petits entiers", i => i, 12, 5000);
    essaie<int>("entiers", i => (i - 300) * 4294967296, 600, 12000);
    essaie<string>("textes", i => "clé ${i * i}", 400, 12000);
    essaie<string>("longs textes", i => "une clé bien plus longue que huit octets, numéro ${i}", 90, 6000);
    essaie<char>("lettres", i => char(200 + i), 150, 6000);
    essaie<Case>("cases", i => Case { x: i % 20, y: -i / 20 }, 300, 8000);

    // Une file d'attente : la première clé part, une autre arrive. Relire à chaque fois celles qui sont parties prendrait des minutes.
    let file: string[int] = [];
    var sortis = 0;
    for (let i in 0..<300000) { file[i] = "n${i}"; }
    for (let i in 0..<600000) {
        for (let c, v in file) {
            if (c != i || v != "n${i}") { println("file fausse à ${i} : ${c} ${v}"); }
            file.remove(c);
            sortis++;
            break;
        }
        if (i < 300000) { file[i + 300000] = "n${i + 300000}"; }
    }
    println("${sortis} sortis, reste ${file.length}");
    file[7] = "sept";
    for (let c, v in file) { println("${c} ${v}"); }

    // Beaucoup d'éléments, puis presque plus.
    let grand: int[int] = [];
    for (let i in 0..<50000) { grand[i * 1024] = i; }
    for (let i in 0..<50000) { if (i % 100 != 0) { grand.remove(i * 1024); } }
    var total = 0;
    for (let c, v in grand) { if (c != v * 1024) { println("faux"); } total += v; }
    println("${grand.length} ${total} ${grand.contains(1024)} ${grand[102400] ?? -1}");
}
