// Une quarantaine de photos inventées, pour découvrir l'application : des paysages dessinés, datés comme le ferait un appareil.
import exif;

private struct Invente { nom: string; jour: DateTime; }

// Crée ces photos dans un dossier provisoire, et donne son chemin.
method(string) dossierDExemple(fin: DateTime) {
    seedRandom(2026);
    let dossier = createTempFolder()!;
    let paysages: Invente[] = [];
    for (let i in 0..<36) {
        let jour = fin.addDays(-11 * i - random(0..6)).addMinutes(random(0..600));
        let lieu = ["Appareil", "Téléphone", "Téléphone/Vacances"].pick();
        paysages.push(Invente { nom: "${lieu}/IMG_${(1400 - i).alignRight(4, '0')}.png", jour: jour });
    }
    for (let lieu in ["Appareil", "Téléphone/Vacances", "À trier"]) { createFolder("${dossier}/${lieu}"); }
    paysages.parallelMap(p => { dessine("${dossier}/${p.nom}", p.jour); return 0; });
    // Des copies, comme on en trouve partout, et des images sans date.
    for (let i, p in paysages) {
        let nom = p.nom.split('/').pop();
        if (i % 5 == 0) { copyFile("${dossier}/${p.nom}", "${dossier}/À trier/${nom}"); }
        if (i % 9 == 0) { copyFile("${dossier}/${p.nom}", "${dossier}/À trier/${nom.replace(".png", " (1).png")}"); }
    }
    dessine("${dossier}/À trier/carte postale.png", null);
    dessine("${dossier}/À trier/fond d'écran.png", null);
    return dossier;
}

// Efface ce que dossierDExemple a créé, et ce que l'on y a rangé.
method effaceExemple(dossier: string) {
    for (let nom in listFolder(dossier) ?? []) {
        let chemin = "${dossier}/${nom}";
        if (folderExists(chemin)) { effaceExemple(chemin); } else { deleteFile(chemin); }
    }
    deleteFolder(dossier);
}

// Un ciel, un soleil et des collines, différents chaque fois.
private method dessine(chemin: string, jour: DateTime?) {
    let l = 640;
    let h = 480;
    let c = Canvas(l, h);
    let estSoir = random() < 0.35;
    let teinte = random(0..40);
    let haut = if (estSoir) [60 + teinte, 50, 120] else [70, 130 + teinte, 215];
    let bas = if (estSoir) [250, 150 + teinte, 110] else [205, 230, 245];
    for (let y in 0..<h) {
        let part = [0, 1, 2].map(i => haut[i] + (bas[i] - haut[i]) * y / h);
        c.rect(0, y, l, 1, rgb(part[0], part[1], part[2]));
    }
    c.circle(random(60..l - 60), random(60..220), random(24..46), if (estSoir) rgb(255, 214, 150) else rgb(255, 244, 196));
    for (let plan in 0..3) {
        let base = 250 + plan * 55;
        let pente = random(20..60);
        let large = 90 + random(0..120);
        let decale = random(0..600);
        let points = [double(l), double(h), 0.0, double(h)];
        for (let x in 0..l by 16) { points.pushAll([x, base + pente * sin((x + decale) / double(large))]); }
        let ombre = plan * 26;
        c.polygon(points, if (estSoir) rgb(110 - ombre, 70 - ombre / 2, 100 - ombre) else rgb(90 - ombre, 165 - ombre, 95 - ombre / 2));
    }
    c.save(chemin);
    if (jour != null) { poseDate(chemin, jour); }
}

// Ajoute à ce PNG la date de prise de vue, juste après sa description.
private method poseDate(chemin: string, jour: DateTime) {
    let png = readBytes(chemin)!;
    let exif = "eXIf".toBytes() + exifDe("${jour}".replaceFirst("-", ":").replaceFirst("-", ":"), true);
    let morceau: int[] = [];
    morceau.pushInt(exif.length - 4, 4);
    morceau.pushAll(exif);
    morceau.pushInt(controle(exif), 4);
    png.insertAll(8 + 25, morceau);         // la marque du PNG, puis IHDR
    writeBytes(chemin, png);
}

// Le contrôle CRC-32 qui termine chaque morceau d'un PNG.
private method(int) controle(octets: int[]) {
    var c = 0xFFFFFFFF;
    for (let o in octets) {
        c ^= o;
        for (let i in 1..8) { c = if ((c & 1) == 1) c >> 1 ^ 0xEDB88320 else c >> 1; }
    }
    return c ^ 0xFFFFFFFF;
}

test "le contrôle est celui des PNG" { check(controle("IEND".toBytes()) == 0xAE426082); }

test "une photo inventée porte sa date, et reste lisible" {
    let d = createTempFolder()!;
    let noel = date(2026, 12, 25, 18, 30, 5);
    dessine("${d}/a.png", noel);
    let lue = dateDePrise((place, nombre) => readBytes("${d}/a.png", place, nombre) ?? []);
    check(lue != null && "${lue}" == "2026-12-25 18:30:05");
    check(loadImage("${d}/a.png").width == 640);
    effaceExemple(d);
    check(!folderExists(d));
}
