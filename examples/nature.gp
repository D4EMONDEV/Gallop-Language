// Ce qu'est vraiment un fichier, d'après ses premiers octets : son nom peut mentir, pas eux.
//
//   gallop run examples/nature.gp docs/budget.png

// L'endroit d'un fichier où se trouve ce texte, s'il commence bien par lui.
method(bool) commence(octets: int[], texte: string) { return aLa(octets, 0, texte); }

method(bool) aLa(octets: int[], place: int, texte: string) {
    let attendus = texte.toBytes();
    return octets.length >= place + attendus.length && octets.slice(place, place + attendus.length) == attendus;
}

method(string) nature(debut: int[]) {
    if (debut.length >= 24 && debut[0] == 0x89 && aLa(debut, 1, "PNG")) {
        return "une image PNG de ${debut.intAt(16, 4)} × ${debut.intAt(20, 4)} pixels";
    }
    if (debut.length >= 26 && commence(debut, "BM")) {
        return "une image BMP de ${debut.littleIntAt(18, 4)} × ${debut.littleIntAt(22, 4)} pixels";
    }
    if (debut.length >= 10 && commence(debut, "GIF8")) {
        return "une image GIF de ${debut.littleIntAt(6, 2)} × ${debut.littleIntAt(8, 2)} pixels";
    }
    if (debut.length >= 44 && commence(debut, "RIFF") && aLa(debut, 8, "WAVE")) {
        let canaux = debut.littleIntAt(22, 2);
        let secondes = debut.littleIntAt(40, 4) / double(max(debut.littleIntAt(28, 4), 1));
        return "un son WAV de ${round(secondes * 10) / 10.0} s, ${if (canaux == 1) "mono" else "stéréo"}";
    }
    if (debut.length >= 3 && debut.intAt(0, 3) == 0xFFD8FF) { return "une image JPEG"; }
    if (commence(debut, "PK\u{3}\u{4}")) { return "une archive ZIP, ou un document qui en est une"; }
    if (commence(debut, "%PDF")) { return "un document PDF"; }
    if (commence(debut, "\u{7F}ELF")) { return "un programme pour Linux"; }
    if (commence(debut, "MZ")) { return "un programme pour Windows"; }
    if (debut.length == 0) { return "rien : il est vide"; }
    if (debut.any(b => b == 0)) { return "des octets d'un genre inconnu : ${debut.slice(0, min(8, debut.length)).map(b => b.toHex(2)).join(" ")}"; }
    return "sans doute du texte";
}

method(int) main(args: string[]) {
    if (args.length == 0) {
        eprintln("Donnez un ou plusieurs fichiers : gallop run nature.gp photo.png");
        return 1;
    }
    for (let chemin in args) {
        let debut = readBytes(chemin, 0, 64);           // inutile de lire un film entier
        let taille = fileSize(chemin);
        if (debut == null || taille == null) { println("${chemin} : illisible"); continue; }
        println("${chemin} : ${nature(debut)} (${taille} octets)");
    }
    return 0;
}

test "reconnaît ce qu'il connaît" {
    let png = [0x89] + "PNG\r\n\u{1A}\n".toBytes();
    png.pushInt(13, 4);
    png.pushAll("IHDR".toBytes());
    png.pushInt(640, 4);
    png.pushInt(480, 4);
    check(nature(png) == "une image PNG de 640 × 480 pixels");
    check(nature(png.slice(0, 23)) != nature(png));
    check(nature("GIF89a\u{10}\0\u{8}\0".toBytes()) == "une image GIF de 16 × 8 pixels");
    check(nature([0xFF, 0xD8, 0xFF, 0xE0]) == "une image JPEG");
    check(nature("Bonjour".toBytes()) == "sans doute du texte");
    check(nature([1, 0, 254]) == "des octets d'un genre inconnu : 01 00 fe");
    check(nature([]) == "rien : il est vide");
}
