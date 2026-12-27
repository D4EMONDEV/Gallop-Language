// Plusieurs tâches lisent de gros fichiers au fur et à mesure, pendant que d'autres les changent.
method(string) grand(n: int) {
    var s = "";
    for (let i in 0..<n) { s += "ligne ${i} : " + "é".alignLeft(i % 60, '.') + "\n"; }
    return s;
}

// Lit tout, et s'arrête au milieu le temps que le programme principal change le fichier.
method(string) suit(chemin: string, milieu: Channel<int>, suite: Channel<int>, texte: string) {
    let lignes = texte.split('\n');
    var n = 0; var bon = true;
    for (let i, l in readLines(chemin)!) {
        if (i == 10) { milieu.send(1); suite.receive(); }
        if (l != lignes[i]) { bon = false; }
        n++;
    }
    let octets = texte.toBytes();
    return "${bon} ${n} ${octets.length}";
}
method(int) compte(chemin: string, tours: int) {
    var n = 0;
    for (let k in 1..tours) {
        for (let l in readLines(chemin)!) { n += l.length; }
        for (let i, l in readLines(chemin)!) { if (i == 50 * k) { break; } n++; }
        for (let o in readBytes(chemin)!) { n += o; }
    }
    return n;
}
method ecrit(chemin: string, tours: int) {
    for (let k in 1..tours) { writeFile("${chemin}.${k}", "a\n"); deleteFile("${chemin}.${k}"); }
}

method main() {
    let d = createTempFolder()!;
    let texte = grand(12_000);
    let changements: ((string) => void)[] = [
        c => { writeFile(c, "remplacé"); },
        c => { deleteFile(c); },
        c => { appendFile(c, "de plus\n"); },
        c => { writeBytes(c, []); }
    ];
    for (let n, change in changements) {
        let chemin = "${d}/${n}.txt";
        writeFile(chemin, texte);
        let milieu = Channel<int>(); let suite = Channel<int>();
        let taches = [start(() => suit(chemin, milieu, suite, texte)), start(() => suit(chemin, milieu, suite, texte)), start(() => suit(chemin, milieu, suite, texte))];
        for (let t in taches) { milieu.receive(); }
        change(chemin);
        for (let t in taches) { suite.send(1); }
        for (let t in taches) { println("${n} ${t.wait()}"); }
    }

    // Beaucoup de lectures et d'écritures à la fois.
    let gros = "${d}/gros.txt";
    writeFile(gros, texte);
    let seul = compte(gros, 3);
    let lecteurs = [1, 2, 3, 4].map(k => start(() => compte(gros, 3)));
    let ecrivains = [1, 2].map(k => start(() => ecrit("${d}/petit${k}", 150)));
    for (let t in lecteurs) { println(t.wait() == seul); }
    for (let t in ecrivains) { t.wait(); }
    deleteWholeFolder(d);
}
