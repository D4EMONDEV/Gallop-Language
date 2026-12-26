// 1..10 va jusqu'à 10 ; 0..<10 s'arrête avant 10 ; « by » donne le pas.
let MIN = 3;
let MAX = 5;
class Tour { static let N = 2; static var n: int = 3; let fin: int = 4; method(int) somme() { var s = 0; for (let i in 0..fin) { s += i; } return s; } }
method(int) dit(n: int) { println("  dit ${n}"); return n; }
method montre(titre: string, t: int[]) { println("${titre} : ${t.map(x => string(x)).join(" ")}"); }

method bornes() {
    let t: int[] = [];
    for (let i in 1..5) { t.push(i); }
    for (let i in 0..<5) { t.push(i); }
    for (let i in 4..4) { t.push(i); }
    let quatre = 4;
    let zero = 0;
    for (let i in 4..<quatre) { t.push(99); }
    for (let i in 1..zero) { t.push(99); }
    for (let i in 0..<zero) { t.push(99); }
    montre("bornes", t);
    let u: int[] = [];
    for (let i in -2..2) { u.push(i); }
    for (let i in MIN..MAX) { u.push(i); }
    for (let i in MAX - 1..<MAX + 1) { u.push(i); }
    for (let i in Tour.N..Tour.n) { u.push(i); }
    for (let i in (if (zero == 0) 7 else 1).."8".toInt() ?? 0) { u.push(i); }
    montre("calculs", u);
    println(Tour { }.somme());
}

method pas() {
    let t: int[] = [];
    for (let i in 0..100 by 25) { t.push(i); }
    for (let i in 0..<100 by 25) { t.push(i); }
    for (let i in 0..99 by 25) { t.push(i); }
    montre("en avant", t);
    let u: int[] = [];
    for (let i in 10..1 by -3) { u.push(i); }
    for (let i in 10..<1 by -3) { u.push(i); }  // la fin n'est pas comprise non plus en reculant
    for (let i in 3..3 by -1) { u.push(i); }
    let moins = -2;
    for (let i in 5..0 by moins) { u.push(i); }
    for (let i in 0..5 by moins) { u.push(99); }
    montre("en arrière", u);
    let by = 2;                                 // « by » reste un nom comme un autre
    let v: int[] = [];
    for (let i in by..by * 5 by by) { v.push(i); }
    montre("by", v);
}

// Les bornes et le pas sont calculés une seule fois, dans l'ordre.
method ordre() {
    for (let i in dit(1)..dit(5) by dit(2)) { println(i); }
    var fin = 3;
    var tours = 0;
    for (let i in 0..<fin) { fin = 10; tours++; }
    println("${tours} tours, fin ${fin}");
    let t = [1, 2, 3];
    for (let i in 0..<t.length) { t.push(t[i]); }
    montre("doublé", t);
    for (let i in t.length - 1..0 by -1) { if (t[i] % 2 == 0) { t.removeAt(i); } }
    montre("impairs", t);
}

// Ce qui a servi à calculer les bornes est libéré avant le premier tour.
class Borne { let n: int; destructor() { println("  fin de ${n}"); } }
method(string) texte(n: int) { return "é${n}"; }
method libere() {
    for (let i in Borne { n: 1 }.n..Borne { n: 5 }.n by Borne { n: 2 }.n) { println(i); }
    for (let i in texte(1).length..<(texte(22) + "!").length) { let s = texte(i); println(s); }
}

// Le plus grand et le plus petit des entiers ne font pas déborder le compte.
method limites() {
    for (let i in 9223372036854775806..9223372036854775807) { println(i); }
    for (let i in -9223372036854775807..-9223372036854775808 by -1) { println(i); }
    for (let i in 0..9223372036854775807 by 9223372036854775807) { println(i); }
    for (let i in 9223372036854775807..-9223372036854775808 by -9223372036854775808) { println(i); }
    var n = 0;
    for (let i in -9223372036854775808..9223372036854775807) { n++; if (n == 3) { println(i); break; } }
    let max = 9223372036854775807;
    for (let i in max..<max) { println("jamais"); }
    for (let i in max..-max - 1) { println("jamais"); }
}

method caracteres() {
    var s = "";
    for (let c in 'a'..'f') { s += c; }
    for (let c in 'f'..<'a' by -2) { s += c; }
    for (let c in 'à'..'é') { s += c; }
    println(s);
    for (let c in '\u{D7FE}'..'\u{E001}') { printf("${int(c)} "); } // saute les codes qui ne sont pas des caractères
    println("");
}

method sorties() {
    for (let i in 0..9) {
        if (i % 2 == 0) { continue; }
        if (i > 6) { break; }
        for (let j in 0..<i) { if (j == 2) { break; } printf("${i}${j} "); }
    }
    println("");
    let f: (() => int)[] = [];
    for (let i in 1..3) { f.push(() => i * 10); }       // chaque tour a son propre i
    println(f.map(g => string(g())).join(" "));
    let cherche = (x: int) => { for (let i in 0..100) { if (i * i >= x) { return i; } } return -1; };
    println("${cherche(50)} ${cherche(99999)}");
    var noms: string[] = [];
    for (let i in 1..3) { let nom = "n${i}"; if (i == 2) { continue; } noms.push(nom + "!"); }
    println(noms.join(" "));
    var x: int? = null;
    for (let i in 0..3) { if (x != null) { printf("${x + i} "); } x = i; }
    println("");
}

method main() {
    bornes();
    pas();
    ordre();
    libere();
    limites();
    caracteres();
    sorties();
}
