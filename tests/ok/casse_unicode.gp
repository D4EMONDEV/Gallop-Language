// Majuscules et minuscules de tous les caractères, résumées en un nombre, puis les lettres sans accent, traitées huit par huit.
method main() {
    var h = 0;
    for (let c in 0..0x1FFFF) {
        if (c >= 0xD800 && c <= 0xDFFF) { continue; }
        let k = char(c);
        h = (h * 31 + int(k.toUpper()) * 7 + int(k.toLower())) % 1_000_000_007;
    }
    println(h);
    let bords = "aZ`{@[zAéßÿaZ`{@[zAéaZ`{@[zAé";
    for (let i in 0..9) {
        let s = bords.substring(i, 24 - i);
        println("${s.toUpper()} ${s.toLower()}");
    }
}
