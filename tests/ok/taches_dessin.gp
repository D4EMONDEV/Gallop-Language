// Des images préparées par plusieurs tâches.
struct Vignette { titre: string; image: Canvas; }

method(Canvas) carte(n: int) {
    let c = Canvas(60, 40);
    c.clear(rgb(n * 20, 10, 200));
    c.circle(30, 20, 15, Color.White);
    c.text(5, 5, "n° ${n}", 14, Color.Black);
    return c;
}

method(int) blancs(c: Image) {
    var n = 0;
    for (let y in 0..<c.height) { for (let x in 0..<c.width) { if (c.colorAt(x, y) == rgb(255, 255, 255)) { n++; } } }
    return n;
}

method main() {
    let seul = [1, 2, 3, 4, 5, 6, 7, 8].map(n => carte(n));
    let ensemble = [1, 2, 3, 4, 5, 6, 7, 8].parallelMap(n => carte(n));
    println(ensemble.length);
    var pareils = true;
    for (let i in 0..<8) {
        for (let y in 0..<40) { for (let x in 0..<60) { if (seul[i].colorAt(x, y) != ensemble[i].colorAt(x, y)) { pareils = false; } } }
    }
    println(pareils);

    // Chaque tâche a sa propre copie d'une image.
    let feuille = Canvas(20, 20);
    let dessine = start(() => { feuille.clear(Color.White); return blancs(feuille); });
    println("${dessine.wait()} ${blancs(feuille)}");
    let recu = Channel<Vignette>();
    start(() => {
        let c = Canvas(4, 4);
        c.clear(Color.White);
        recu.send(Vignette { titre: "blanche", image: c });
        c.clear(Color.Black);
        recu.close();
    });
    for (let v in recu) { println("${v.titre} ${blancs(v.image)}"); }

    let ouvre = start(() => { try { Window("non", 10, 10); } catch (e: MediaError) { return e.message; } return "?"; });
    println(ouvre.wait());
    try { start(() => loadImage("/inexistante.png")).wait(); } catch (e: MediaError) { println(e.message); }
}
