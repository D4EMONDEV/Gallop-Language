// La date de prise de vue que l'appareil a écrite dans la photo, en « Exif » : le même petit tableau dans un JPEG, un PNG, un WebP, un
// HEIC, et au tout début des fichiers bruts des appareils (DNG, CR2, NEF, ARW).

private let MARQUE = "Exif\u{0}\u{0}";
private let LOIN = 262144;                  // un HEIC l'annonce dans ses premiers octets, ou pas du tout

private exception Incomprise { }            // le fichier s'arrête trop tôt, ou ne dit pas ce qu'il devrait

// La date de cette photo. `lis` donne ses octets à partir d'une place : moins que demandé à la fin du fichier.
method(DateTime?) dateDePrise(lis: (int, int) => int[]) {
    try {
        let place = placeExif(lis);
        return if (place == null) null else Exif(lis, place).date();
    } catch (e: Incomprise) { return null; }
}

// --- Trouver l'Exif ---

// Le texte que forment ces octets, si c'en est un.
private method(string?) int[].mot(place: int, nombre: int) { return slice(place, place + nombre).toText(); }

// L'endroit où il commence, ou null.
private method(int?) placeExif(lis: (int, int) => int[]) {
    let debut = lis(0, 16);
    if (debut.length < 16) { return null; }
    if (estTiff(debut)) { return 0; }
    if (debut.intAt(0, 2) == 0xFFD8) { return dansJpeg(lis); }
    if (debut[0] == 0x89 && debut.mot(1, 3) == "PNG") { return dansMorceaux(lis, 8, false); }
    if (debut.mot(0, 4) == "RIFF" && debut.mot(8, 4) == "WEBP") { return dansMorceaux(lis, 12, true); }
    if (debut.mot(4, 4) == "ftyp") { return dansHeic(lis); }
    return null;
}

// « II » ou « MM », selon l'ordre des octets, puis 42.
private method(bool) estTiff(o: int[]) {
    return o.length >= 4 && (o.intAt(0, 4) == 0x49492A00 || o.intAt(0, 4) == 0x4D4D002A);
}

// Un JPEG est une suite de segments : FF, un genre, une longueur sur deux octets qui se compte elle-même.
private method(int?) dansJpeg(lis: (int, int) => int[]) {
    var p = 2;
    while (true) {
        let s = lis(p, 10);
        if (s.length < 10 || s[0] != 0xFF) { return null; }
        if (s[1] == 0xFF) { p++; continue; }                                    // du remplissage
        if (s[1] == 0xDA || s[1] == 0xD9) { return null; }                      // l'image commence, ou le fichier finit
        if (s[1] == 0xE1 && s.mot(4, 6) == MARQUE) { return p + 10; }
        p += 2 + max(2, s.intAt(2, 2));
    }
}

// Un PNG et un WebP sont des suites de morceaux qui ont un nom et une longueur.
private method(int?) dansMorceaux(lis: (int, int) => int[], premier: int, estWebp: bool) {
    var p = premier;
    while (true) {
        let m = lis(p, 14);
        if (m.length < 14) { return null; }
        let longueur = if (estWebp) m.littleIntAt(4, 4) else m.intAt(0, 4);
        if (m.mot(if (estWebp) 0 else 4, 4) == (if (estWebp) "EXIF" else "eXIf")) {
            return if (m.mot(8, 6) == MARQUE) p + 14 else p + 8;    // certains programmes répètent la marque
        }
        p += if (estWebp) 8 + longueur + longueur % 2 else 12 + longueur;       // un PNG ajoute un contrôle, un WebP arrondit à deux
    }
}

// Un HEIC range l'Exif où il veut, et dit où dans des tables compliquées. On cherche plutôt sa marque, suivie d'un vrai début.
private method(int?) dansHeic(lis: (int, int) => int[]) {
    let o = lis(0, LOIN);
    for (let p in 0..<o.length - 10) {
        if (o[p] == 0x45 && o[p + 1] == 0x78 && o.mot(p, 6) == MARQUE && estTiff(o.slice(p + 6, p + 10))) { return p + 6; }
    }
    return null;
}

// --- Le lire ---

// Des tables de lignes : un numéro, un genre, un nombre de valeurs, puis la valeur ou l'endroit où elle est.
private class Exif {
    private let lis: (int, int) => int[];
    private let debut: int;                 // toutes les places se comptent d'ici
    private let estPetit: bool;             // l'octet le plus faible d'abord

    constructor(lis: (int, int) => int[], debut: int) {
        this.lis = lis;
        this.debut = debut;
        let o = lis(debut, 4);
        if (!estTiff(o)) { throw Incomprise { }; }
        estPetit = o[0] == 0x49;
    }

    private method(int[]) octets(place: int, nombre: int) {
        let o = lis(debut + place, nombre);
        if (o.length < nombre) { throw Incomprise { }; }
        return o;
    }

    private method(int) entier(o: int[], place: int, nombre: int) {
        return if (estPetit) o.littleIntAt(place, nombre) else o.intAt(place, nombre);
    }

    // Les valeurs de cette table, d'après leur numéro.
    private method(int[int]) table(place: int) {
        let nombre = entier(octets(place, 2), 0, 2);
        let lignes = octets(place + 2, nombre * 12);
        let valeurs: int[int] = [];
        for (let i in 0..<nombre) { valeurs[entier(lignes, i * 12, 2)] = entier(lignes, i * 12 + 8, 4); }
        return valeurs;
    }

    // La prise de vue, sinon la numérisation, sinon la date du fichier d'après l'appareil.
    method(DateTime?) date() {
        let premiere = table(entier(octets(4, 4), 0, 4));
        let detail = if (let place = premiere[0x8769]) table(place) else [];
        for (let place in [detail[0x9003], detail[0x9004], premiere[0x0132]]) {
            if (let p = place && let d = dateEcrite(lis(debut + p, 19))) { return d; }
        }
        return null;
    }
}

// « 2026:12:25 18:30:00 ». Un appareil jamais réglé écrit des zéros ou des espaces.
private method(DateTime?) dateEcrite(octets: int[]) {
    let texte = octets.toText() ?? "";
    if (texte.length != 19 || texte[4] != ':' || texte[7] != ':') { return null; }
    return "${texte.substring(0, 4)}-${texte.substring(5, 7)}-${texte.substring(8)}".toDate();
}

// --- En fabriquer un, pour les photos inventées et les tests ---

// Un Exif qui ne contient qu'une date.
method(int[]) exifDe(date: string, estPetit: bool) {
    let o = (if (estPetit) "II*\u{0}" else "MM\u{0}*").toBytes();
    let pose = (n: int, taille: int) => { if (estPetit) { o.pushLittleInt(n, taille); } else { o.pushInt(n, taille); } };
    pose(8, 4);                                 // la première table suit
    for (let ligne in [[0x8769, 4, 1, 26], [0x9003, 2, 20, 44]]) {
        pose(1, 2);                             // une seule ligne
        pose(ligne[0], 2);
        pose(ligne[1], 2);
        pose(ligne[2], 4);
        pose(ligne[3], 4);
        pose(0, 4);                             // pas d'autre table
    }
    return o + date.toBytes() + [0];
}

// Un JPEG sans image, qui s'arrête après son Exif.
private method(int[]) faux(exif: int[]) {
    let o = [0xFF, 0xD8, 0xFF, 0xE0, 0, 4, 1, 2, 0xFF, 0xFF, 0xE1];
    o.pushInt(exif.length + 8, 2);
    return o + MARQUE.toBytes() + exif + [0xFF, 0xDA, 0, 0, 0, 0, 0, 0, 0, 0];
}

private method(DateTime?) dateDans(o: int[]) {
    return dateDePrise((place, nombre) => o.slice(min(place, o.length), min(place + nombre, o.length)));
}

private method(string) enTexte(d: DateTime?) { return if (d == null) "rien" else "${d}"; }

test "lit la date d'un JPEG, dans les deux ordres" {
    check(enTexte(dateDans(faux(exifDe("2026:12:25 18:30:05", true)))) == "2026-12-25 18:30:05");
    check(enTexte(dateDans(faux(exifDe("1999:01:31 00:00:00", false)))) == "1999-01-31 00:00:00");
}

test "une date vide ou impossible n'en est pas une" {
    for (let texte in ["0000:00:00 00:00:00", "    :  :     :  :  ", "2026:13:01 00:00:00", "2026:02:30 10:00:00", "2026-12-25 18:30:05", "2026:12:25"]) {
        check(dateDans(faux(exifDe(texte, true))) == null);
    }
}

test "lit un PNG, un WebP, un HEIC et un fichier brut" {
    let exif = exifDe("2020:02:29 12:00:00", false);
    let png = [0x89] + "PNG\r\n\u{1A}\n".toBytes() + [0, 0, 0, 3] + "tEXtabc".toBytes() + [0, 0, 0, 0];
    png.pushInt(exif.length, 4);
    check(enTexte(dateDans(png + "eXIf".toBytes() + exif)) == "2020-02-29 12:00:00");
    let webp = "RIFF".toBytes() + [0; 4] + "WEBPVP8 ".toBytes() + [3, 0, 0, 0, 1, 2, 3, 0] + "EXIF".toBytes();
    webp.pushLittleInt(exif.length + 6, 4);
    check(enTexte(dateDans(webp + MARQUE.toBytes() + exif)) == "2020-02-29 12:00:00");
    check(enTexte(dateDans([0, 0, 0, 24] + "ftypheic".toBytes() + [0; 50] + "Exif Ex".toBytes() + MARQUE.toBytes() + [1, 2, 3, 4] + MARQUE.toBytes() + exif)) == "2020-02-29 12:00:00");
    check(enTexte(dateDans(exif)) == "2020-02-29 12:00:00");
}

test "un fichier coupé n'importe où ne donne rien de faux" {
    let entier = faux(exifDe("2026:12:25 18:30:05", true));
    let attendu = entier.length - 11;       // sans le 0 final, ni ce qui suit
    for (let n in 0..entier.length) { check(enTexte(dateDans(entier.slice(0, n))) == (if (n >= attendu) "2026-12-25 18:30:05" else "rien")); }
}
