// La date d'un fichier, et si l'on écrit sur un écran.
method main() {
    let d = createTempFolder()!;
    let avant = now();
    writeFile("${d}/a.txt", "a");
    let quand = fileDate("${d}/a.txt")!;
    println(quand >= avant.addSeconds(-2) && quand <= now().addSeconds(2));
    println(fileDate("${d}/absent") == null);
    println(fileDate(d) != null);
    println((fileDate("${d}/absent") ?? date(2026, 12, 25)).year);
    if (let q = fileDate("${d}/a.txt")) { println(q.weekday >= 1 && q.weekday <= 7 && q == quand); }
    println(isTerminal());          // les essais lisent ce que ce programme affiche
}
