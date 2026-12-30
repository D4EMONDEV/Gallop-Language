// Lire et écrire des octets : readBytes, writeBytes, appendBytes, fileSize, toBytes, toText, intAt, pushInt et toInt(base).
let SIGNATURE: int[4] = [0x89, 0x50, 0x4E, 0x47];

class Lecteur {
    let octets: int[];
    var place: int = 0;
    method(int) nombre(taille: int) {
        place += taille;
        return octets.littleIntAt(place - taille, taille);
    }
}

method(int) dit(nom: string, n: int) {
    printf("${nom} ");
    return n;
}
method(int[]) tableau(nom: string, t: int[]) {
    printf("${nom} ");
    return t;
}
method(string) montre(t: int[]?) { return if (t == null) "null" else "${t}"; }

// La même chose, écrite sans ces méthodes.
method(int) assemble(t: int[], place: int, taille: int, petit: bool) {
    var total = 0;
    var poids = 1;
    for (let i in 0..<taille) {
        total = wrap(total + t[if (petit) place + i else place + taille - 1 - i] * poids);
        poids = wrap(poids * 256);
    }
    return total;
}

method verifie(juste: bool, message: string) { if (!juste) { println("FAUX : ${message}"); exit(1); } }

method hasard() {
    seedRandom(7);
    for (let tour in 1..400) {
        let t: int[] = [];
        for (let i in 1..random(1..24)) { t.push(if (random(1..4) == 1) [0, 127, 128, 255].pick() else random(0..255)); }
        let taille = random(1..min(8, t.length));
        let place = random(0..t.length - taille);
        let fort = t.intAt(place, taille);
        let faible = t.littleIntAt(place, taille);
        verifie(fort == assemble(t, place, taille, false), "intAt(${place}, ${taille}) de ${t}");
        verifie(faible == assemble(t, place, taille, true), "littleIntAt(${place}, ${taille}) de ${t}");
        let o: int[] = [];
        o.pushInt(fort, taille);
        o.pushLittleInt(faible, taille);
        verifie(o.slice(0, taille) == t.slice(place, place + taille)
            && o.slice(taille) == t.slice(place, place + taille), "${o} pour ${t}");
        // Un nombre négatif s'écrit sur la même place, et se retrouve en étendant son signe.
        let bits = 64 - 8 * taille;
        let signe = fort << bits >> bits;
        let p: int[] = [];
        p.pushInt(signe, taille);
        verifie(p == t.slice(place, place + taille), "${signe} sur ${taille}");
        let n = random(-1000000..1000000) * random(1..1000000000);
        let base = random(2..36);
        verifie((texteEn(n, base).toInt(base) ?? -1) == n, "${n} en base ${base}");
        verifie((n.toHex().toInt(16) ?? 0) == n && (n.toBinary().toInt(2) ?? 0) == n, "${n}");
    }
    println("400 tours");
}

method(string) texteEn(n: int, base: int) {
    let chiffres = "0123456789abcdefghijklmnopqrstuvwxyz";
    var texte = "";
    var reste = abs(n);
    while (reste > 0 || texte == "") {
        let c = chiffres[reste % base];
        texte = "${if (random(1..2) == 1) c else c.toUpper()}${texte}";
        reste /= base;
    }
    return if (n < 0) "-${texte}" else texte;
}

method main() {
    let dossier = createTempFolder()!;
    let x = "${dossier}/x.bin";

    println("-- fichiers");
    println("${fileSize(x) ?? -1} ${montre(readBytes(x))} ${montre(readBytes(dossier))} ${montre(readBytes(dossier, 0, 0))} ${fileSize(dossier) ?? -1}");
    println("${writeBytes(x, [])} ${fileSize(x) ?? -1} ${montre(readBytes(x))}");
    println("${writeBytes(x, [0, 1, 254, 255])} ${appendBytes(x, "é\n".toBytes())} ${fileSize(x) ?? -1}");
    println(montre(readBytes(x)));
    println("${montre(readBytes(x, 0, 2))} ${montre(readBytes(x, 2, 3))} ${montre(readBytes(x, 5, 100))} ${montre(readBytes(x, 7, 1))} ${montre(readBytes(x, 900, 1))} ${montre(readBytes(x, 1, 0))}");
    println("${writeBytes("${dossier}/absent/x", [1])} ${appendBytes(dossier, [1])} ${writeBytes(x + "\0", [1])} ${montre(readBytes(x + "\0"))} ${fileSize(x + "\0") ?? -1}");
    println("${writeBytes(x, [7])} ${montre(readBytes(x))}");
    writeBytes(x, [0xEF, 0xBB, 0xBF, 0x41]);                // la marque de Windows : readFile la retire, readBytes la garde
    println("${montre(readBytes(x))} ${(readFile(x) ?? "").length}");
    println("${montre(readBytes("/dev/null"))} ${(readBytes("/proc/self/stat") ?? []).length > 10}");

    println("-- gros fichier");
    let gros: int[] = [];
    for (let i in 0..<100003) { gros.push(i * 7 & 0xFF); }
    println("${writeBytes(x, gros)} ${fileSize(x) ?? -1} ${readBytes(x) ?? [] == gros}");
    println("${readBytes(x, 16383, 2) ?? [] == gros.slice(16383, 16385)} ${readBytes(x, 1, 70000) ?? [] == gros.slice(1, 70001)}");
    println("${readBytes(x, 100000, 9223372036854775807) ?? [] == gros.slice(100000)}");

    println("-- un tube, où l'on ne peut pas sauter");
    let tube = "${dossier}/tube";
    runProgram("sh", ["-c", "mkfifo \"$1\" && (printf abcdefghij > \"$1\") > /dev/null 2>&1 &", "sh", tube]);
    while (!fileExists(tube)) { sleep(0.01); }
    println("${montre(readBytes(tube, 3, 4))} ${deleteFile(tube)}");

    println("-- texte");
    println("${"".toBytes()} ${"aé€😀".toBytes()} ${"\0".toBytes()}");
    println("${"aé€😀".toBytes().toText() ?? "null"} ${([0; 0].toText() ?? "null") == ""} ${[0x41, 0, 0x42].toText()!.length} ${"été".toBytes().toText()!.length}");
    let faux = [[0xC3], [0x80], [0xC0, 0x80], [0xE2, 0x82], [0xED, 0xA0, 0x80], [0xF5, 0x80, 0x80, 0x80], [0x41, 0xFF], [0xF4, 0x90, 0x80, 0x80]];
    println(faux.map(t => t.toText() ?? "null").join(" "));

    println("-- nombres");
    println("${SIGNATURE.intAt(0, 4)} ${SIGNATURE.littleIntAt(0, 4)} ${SIGNATURE.intAt(3, 1)} ${SIGNATURE.toText() ?? "null"}");
    let o: int[] = [];
    o.pushInt(640, 4);
    o.pushLittleInt(640, 4);
    o.pushInt(-2, 2);
    o.pushLittleInt(-2, 2);
    for (let n in [255, -128, 0, 127]) { o.pushInt(n, 1); }
    println(o);
    println("${o.intAt(0, 4)} ${o.littleIntAt(4, 4)} ${o.intAt(8, 2)} ${o.intAt(8, 2) << 48 >> 48} ${o.littleIntAt(10, 2) << 48 >> 48}");
    let bords: int[] = [];
    bords.pushInt(9223372036854775807, 8);
    bords.pushLittleInt(-9223372036854775807 - 1, 8);
    bords.pushInt(-1, 8);
    println(bords);
    println("${bords.intAt(0, 8)} ${bords.littleIntAt(8, 8)} ${bords.intAt(16, 8)} ${bords.intAt(16, 7)}");
    let l = Lecteur { octets: [1, 2, 0, 3, 0, 0, 0] };
    println("${l.nombre(1)} ${l.nombre(2)} ${l.nombre(4)}");

    println("-- ordre des calculs");
    println(tableau("t", [1, 2, 3, 4]).intAt(dit("place", 1), dit("taille", 2)));
    tableau("t", o).pushInt(dit("nombre", 5), dit("taille", 1));
    println("");
    var chemin = "${dossier}/y";
    println(montre(readBytes("${chemin}${dit("chemin", 1)}", dit("début", 0), dit("nombre", 1))));
    writeBytes(chemin, [10, 11, 12, 13, 14]);
    let l2 = Lecteur { octets: [1, 1, 1] };
    println(montre(readBytes(chemin, l2.place, l2.nombre(2) - 254)));   // la place d'avant nombre()
    var t = [9, 8, 7];
    println("${t.intAt(0, 1) + t.pop() + t.length} ${t.toText()!.length}");

    println("-- toInt(base)");
    let textes = ["ff", "FF", "0", "-10", "+7f", "", "-", "0xff", " 1", "g", "7fffffffffffffff", "8000000000000000", "-8000000000000000", "-8000000000000001", "ffffffffffffffff", "10000000000000000"];
    println(textes.map(s => "${s.toInt(16) ?? 0}").join(" "));
    println(["101", "102", "1", "1111111111111111111111111111111111111111111111111111111111111111"].map(s => "${s.toInt(2) ?? 0}").join(" "));
    println("${"777".toInt(8) ?? 0} ${"z".toInt(36) ?? 0} ${"9223372036854775807".toInt(10) ?? 0} ${"9223372036854775808".toInt(10) ?? 0} ${"12".toInt(2 + 1) ?? 0} ${"é".toInt(16) ?? 0}");

    hasard();
    deleteFile(x);
    deleteFile(chemin);
    println(deleteFolder(dossier));
}
