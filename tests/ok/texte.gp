class Cheval { var nom: string = "Épona"; method(string) renomme() { nom = "Jolly" + "!"; return "ok"; } }

method(bool) estChiffre(c: char) { return c >= '0' && c <= '9'; }

method(string) type(x: char) { return "char"; }
method(string) type(x: string) { return "string"; }
method(string) type(x: int) { return "int"; }

method(string) inverse(s: string) {
    var r = "";
    for (var i = s.length - 1; i >= 0; i--) { r += s[i]; }
    return r;
}

method(string) liste(t: string[]) {
    var r = "${t.length}:";
    for (let x in t) { r += "<" + x + ">"; }
    return r;
}

method main() {
    // Longueurs et indices en caractères, avec des tailles UTF-8 de 1 à 4 octets.
    let s = "aé€🐎z";
    println("${s.length} ${s[0]}${s[1]}${s[2]}${s[3]}${s[4]} ${s[2]} ${s[4]} ${s[1]}");
    println("${inverse(s)} ${inverse("abc")} ${inverse("")} ${"été" + "é"}");
    println("${s.substring(1, 3)} ${s.substring(3)} [${s.substring(5)}] [${s.substring(2, 2)}] ${s.substring(0, 5) == s}");

    // char
    let c = 'é';
    println("${c} ${int(c)} ${int('A')} ${char(66)} ${char(int('a') + 1)} ${'a' < 'b'} ${'a' == s[0]} ${'\n' == '\u{A}'} ${'\''}${'"'}");
    println("${type('a')} ${type("a")} ${type(s[0])} ${type(int('a'))} ${string('x') + "y" + 'z'} ${'<' + "b"}");
    let voyelles = ['a', 'e', 'é'];
    println("${voyelles.length} ${voyelles[2]}");
    var total = 0;
    for (let x in "a1b22é3") { if (estChiffre(x)) { total += int(x) - int('0'); } }
    println("${total}");

    // Construction : les longueurs restent justes.
    var t = "x";
    println("${t.length}");
    t += 'é'; t += "ê"; t += t; t += '!';
    println("${t} ${t.length} ${t[3]} ${t[6]}");
    let garde = t;
    t += "?";
    println("${garde.length} ${t.length} ${t[7]}");
    for (let x in t) { if (x == '!') { t += "nouveau"; } }
    println(t);

    // Recherche.
    let p = "le café est au café";
    println("${p.indexOf("café")!} ${p.indexOf('a')!} ${p.indexOf("thé") == null} ${p.indexOf("")!} ${"".indexOf("a") == null}");
    println("${p.contains("fé e")} ${p.contains('z')} ${p.startsWith("le ")} ${p.startsWith("café")} ${p.endsWith('é')} ${"a".endsWith("aa")}");
    println("${"aab".indexOf("ab")!} ${"ababac".contains("abac")}");

    // Découpage et nettoyage.
    println("${liste("a,b,,c".split(','))} ${liste("".split(","))} ${liste("un -> deux".split(" -> "))} ${liste(",".split(","))}");
    println("[${"  \t été \r\n".trim()}] [${"   ".trim()}] [${"net".trim()}]");

    // Nombres.
    println("${"42".toInt()!} ${"-7".toInt()!} ${"+5".toInt()!} ${"-9223372036854775808".toInt()!} ${"007".toInt()!}");
    for (let m in ["", "-", "4 2", "12a", "9223372036854775808", "-9223372036854775809", "1.5", "é"]) {
        printf("${m.toInt() == null} ");
    }
    println();
    println("${"2.5".toDouble()!} ${"-1e3".toDouble()!} ${"3".toDouble()!} ${".5".toDouble()!} ${"1.".toDouble()!}");
    for (let m in ["", ".", "1,5", "nan", "inf", "0x10", "1e", "1e999", " 1"]) { printf("${m.toDouble() == null} "); }
    println();

    // Un champ remplacé pendant l'expression.
    let ch = Cheval {};
    println("${ch.nom.substring(1)}${ch.renomme()}${ch.nom.length} ${ch.nom[0]}");
    println("${"${ch.nom}é".length} ${("a" + "é")[1]}");

    // Long texte accentué, parcouru par indices.
    var long = "";
    for (var i = 0; i < 100000; i++) { long += 'é'; long += 'a'; }
    var n = 0;
    for (var i = 0; i < long.length; i++) { if (long[i] == 'a') { n++; } }
    println("${long.length} ${n} ${long[199999]} ${long[0]} ${long[100000]}");
}
