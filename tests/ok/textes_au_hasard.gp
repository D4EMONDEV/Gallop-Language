// Ce que le moteur fait huit octets à la fois, comparé à la même chose faite caractère par caractère, sur des textes de toutes les tailles.
method(char[]) letters(s: string) {
    let all: char[] = [];
    for (let c in s) { all.push(c); }
    return all;
}

method(string) made(from: char[], length: int) {
    var s = "";
    for (let _ in 1..length) { s += from.pick(); }
    return s;
}

method(string[]) cut(s: string, by: char) {
    let all: string[] = [];
    var piece = "";
    for (let c in s) { if (c == by) { all.push(piece); piece = ""; } else { piece += c; } }
    all.push(piece);
    return all;
}

method main() {
    seedRandom(2026);
    let kinds = [letters("abyzABYZ@[`{ 09"), letters("abcyzAZ éàçêùÉÀþÿ÷×ß"), letters("aÿŸœŒ½€ñÑ🐴ıİſÅå;"), letters(";;:a:"), letters("a;é;:")];
    let lines = [letters("ab\n"), letters("aaaaaaaaaaaaaaaaaaaaaé\n"), letters("é\r\n🐴 "), letters("\n"), letters("abcdefghij klmnop")];
    var wrong = 0;
    for (let turn in 1..40000) {
        let s = made(kinds[turn % 5], random(0..35));
        var upper = ""; var lower = ""; var length = 0;
        for (let c in s) { upper += "${c}".toUpper(); lower += "${c}".toLower(); length++; }
        if (s.toUpper() != upper || s.toLower() != lower) { wrong++; println("casse de « ${s} »"); }
        if (s.length != length) { wrong++; println("longueur de « ${s} »"); }
        let pieces = s.split(';');
        if (pieces != cut(s, ';')) { wrong++; println("découpage de « ${s} »"); }
        for (let p in pieces) { var n = 0; for (let _ in p) { n++; } if (p.length != n) { wrong++; println("longueur du morceau « ${p} »"); } }
        if (pieces.join(";") != s) { wrong++; println("réunion de « ${s} »"); }
        // Deux textes égaux faits autrement, puis presque égaux.
        let same = "${s}-".substring(0, length);
        let other = "${s}${"ab"[turn % 2]}";
        if (same != s || other == s || other == "${s}${"ba"[turn % 2]}") { wrong++; println("égalité de « ${s} »"); }
        let places = [same: turn, other: -turn];
        if (places[s] != turn || places["${s}${"ab"[turn % 2]}"] != -turn || places["${s}${"ba"[turn % 2]}"] != null) { wrong++; println("clé « ${s} »"); }
    }
    let path = "${createTempFolder()!}/lignes.txt";
    for (let turn in 1..300) {
        let s = made(lines[turn % 5], random(0..200)).replace("\r", if (turn % 2 == 0) "" else "~");
        writeFile(path, s);
        let expected = cut(s, '\n');
        if (expected.last() == "") { expected.pop(); }
        if (readLines(path)! != expected) { wrong++; println("lignes de « ${s} »"); }
        for (let i, l in readLines(path)!) { if (l != expected[i] || l.length != letters(l).length) { wrong++; println("ligne « ${l} »"); } }
    }
    println("${wrong} faute(s)");
}
