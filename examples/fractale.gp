// L'ensemble de Mandelbrot, calculé une ligne après l'autre, puis par tous les processeurs à la fois.
// usage : gallop run examples/fractale.gp [image.png]

let LARGEUR = 78;
let HAUTEUR = 30;
let ETAPES = 200000;        // plus il y en a, plus le bord est précis, et plus le calcul est long

// Combien d'étapes avant que ce point ne s'échappe ? Ceux de l'ensemble ne s'échappent jamais.
method(int) etapes(cx: double, cy: double, limite: int) {
    var x = 0.0;
    var y = 0.0;
    for (let i in 0..<limite) {
        let suivant = x * x - y * y + cx;
        y = 2 * x * y + cy;
        x = suivant;
        if (x * x + y * y > 4) { return i; }
    }
    return limite;
}

method(string) ligne(rang: int) {
    var texte = "";
    for (let colonne in 0..<LARGEUR) {
        let n = etapes(colonne * 3.0 / LARGEUR - 2.2, rang * 2.4 / HAUTEUR - 1.2, ETAPES);
        texte += match (n) { 0..2 => " "; 3..5 => "."; 6..9 => ":"; 10..20 => "+"; ETAPES => "@"; else => "*"; };
    }
    return texte;
}

// Une bande de l'image, haute d'un seul pixel.
method(Canvas) bande(rang: int, cote: int) {
    let c = Canvas(cote, 1);
    for (let x in 0..<cote) {
        let n = etapes(x * 3.0 / cote - 2.2, rang * 3.0 / cote - 1.5, 500);
        c.point(x, 0, if (n == 500) Color.Black else rgb(n * 9, n * 4, 60 + n * 3));
    }
    return c;
}

method(int[]) rangs(nombre: int) {
    let t: int[] = [];
    t.pushAll(0..<nombre);
    return t;
}

method main(args: string[]) {
    let debut = clock();
    let une = rangs(HAUTEUR).map(r => ligne(r));
    let milieu = clock();
    let ensemble = rangs(HAUTEUR).parallelMap(r => ligne(r));
    let fin = clock();

    println(ensemble.join("\n"));
    println("même résultat           : ${if (une == ensemble) "oui" else "non"}");
    println("une ligne après l'autre : ${millisecondes(milieu - debut)} ms");
    println("toutes ensemble         : ${millisecondes(fin - milieu)} ms");

    if (args.length > 0) {
        let cote = 900;
        let image = Canvas(cote, cote);
        for (let y, b in rangs(cote).parallelMap(r => bande(r, cote))) { image.image(b, 0, y); }
        try { image.save(args[0]); println("image rangée dans ${args[0]}"); } catch (e: MediaError) { eprintln(e.message); }
    }
}

method(int) millisecondes(secondes: double) { return round(secondes * 1000); }
