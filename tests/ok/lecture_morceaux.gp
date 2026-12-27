// Un gros fichier se lit au fur et à mesure dans un « for ». La boucle voit pourtant toujours ce qu'il contenait en l'ouvrant.
exception Assez { n: int; }

// Tout lire d'abord, dans une variable, puis au fur et à mesure : c'est pareil.
method(string) pareil(chemin: string) {
    let lignes = readLines(chemin)!;
    let octets = readBytes(chemin)!;
    var n = 0; var bon = true;
    for (let l in readLines(chemin)!) { if (l != lignes[n]) { bon = false; } n++; }
    var m = 0;
    for (let i, l in readLines(chemin) ?? []) { if (i != m || l != lignes[i]) { bon = false; } m++; }
    var k = 0;
    for (let i, o in readBytes(chemin)!) { if (i != k || o != octets[i]) { bon = false; } k++; }
    var p = 0; var somme = 0;
    for (let o in readBytes(chemin) ?? []) { p++; somme += o * 1000; }
    return "${bon && n == lignes.length && m == n && k == octets.length && p == k && somme == octets.sum() * 1000} ${n} ${k} "
        + "${readFile(chemin)!.length} ${readFile(chemin)! == (octets.toText() ?? "")}";
}

method(int) cherche(chemin: string, debut: string) {
    for (let i, l in readLines(chemin) ?? return -1) { if (l.startsWith(debut)) { return i; } }
    return -2;
}
method(int) lance(chemin: string) {
    for (let i, l in readLines(chemin)!) { if (i == 9000) { throw Assez { n: l.length }; } }
    return 0;
}
method(string) grand(n: int, fin: string) {
    var s = "";
    for (let i in 0..<n) { s += "ligne ${i} : " + "é".alignLeft(i % 90, '.') + fin; }
    return s;
}

method main() {
    let d = createTempFolder()!;
    let a = "${d}/a.txt"; let b = "${d}/b.txt";

    // Des fichiers de toutes les formes.
    writeFile(a, grand(12_000, "\n")); println(pareil(a));
    writeFile(a, "\u{FEFF}" + grand(12_000, "\r\n") + "sans fin"); println(pareil(a));
    writeFile(a, grand(5, "\n") + "x".alignLeft(1_500_000, 'x') + "\r\n\n\n" + grand(9_000, "\n")); println(pareil(a));
    writeFile(a, "y".alignLeft(700_000, 'y')); println(pareil(a));
    writeFile(a, "\n".alignLeft(262_144, '\n') + "\n"); println(pareil(a));
    writeFile(a, "z".alignLeft(262_143, 'z') + "\nfin\n"); println(pareil(a));
    writeFile(a, "z".alignLeft(262_144, 'z') + "\nfin"); println(pareil(a));
    writeFile(a, ""); println(pareil(a));
    writeFile(a, "court"); println(pareil(a));
    let tout: int[] = [];
    for (let i in 0..<600_000) { tout.push(i * i % 251 + (if (i % 70 == 0) 4 else 0)); }
    writeBytes(a, tout); println(pareil(a));          // des octets qui ne forment pas un texte
    println(cherche("${d}/absent", "x"));

    // Sortir de la boucle en chemin, de toutes les façons.
    writeFile(a, grand(12_000, "\n"));
    for (let k in 1..1100) { for (let l in readLines(a)!) { if (l.startsWith("ligne 3 ")) { break; } } }       // chaque fichier est refermé
    println("${cherche(a, "ligne 11000 ")} ${cherche(a, "ligne 2 ")} ${cherche(a, "rien")}");
    try { lance(a); } catch (e: Assez) { println(e.n); }
    var tours = 0;
    for (let l in readLines(a)!) {
        if (l.length % 2 == 0) { continue; }
        for (let m in readLines(a)!) { tours++; if (tours % 100 == 0) { break; } }
        if (tours > 5000) { break; }
    }
    println(tours);

    // Les lignes gardées restent les mêmes.
    let gardees: string[] = [];
    for (let l in readLines(a)!) { if (l.endsWith("é")) { gardees.push(l); } }
    println("${gardees.length} ${gardees[0]} ${gardees.last()}");

    // Changer le fichier pendant ce temps ne change pas la boucle.
    let actions: ((int) => void)[] = [
        i => { appendFile(a, "de plus\n"); },
        i => { if (i == 0) { writeFile(a, "remplacé"); } },
        i => { if (i == 5000) { deleteFile(a); } },
        i => { if (i == 11_999) { deleteFile(a); } },
        i => { if (i == 100) { moveFile(a, b); writeFile(a, "autre"); } },
        i => { if (i == 100) { writeFile(b, "copié"); deleteFile(a); copyFile(b, a); } },
        i => { if (i == 100) { writeBytes(b, [1, 2, 3]); replaceFile(b, a); } },
        i => { if (i == 7000) { writeBytes(a, []); } }
    ];
    for (let action in actions) {
        let texte = grand(12_000, "\n");
        writeFile(a, texte);
        let lignes = texte.split('\n');
        var n = 0; var bon = true;
        for (let i, l in readLines(a)!) {
            if (i % 1000 == 0 || i == 100 || i == 11_999) { action(i); }
            if (l != lignes[i]) { bon = false; }
            n++;
        }
        var k = 0;
        writeFile(a, texte);
        let octets = texte.toBytes();
        for (let i, o in readBytes(a)!) {
            if (i % 1000 == 0 && i / 1000 < 12) { action(i); }
            if (o != octets[i]) { bon = false; }
            k++;
        }
        println("${bon} ${n} ${k == octets.length} ${readLines(a)?.length ?? -1}");
        deleteFile(b);
    }
    deleteWholeFolder(d);
}
