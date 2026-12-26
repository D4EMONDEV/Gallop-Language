// Une clé que l'on vient de chercher n'est pas cherchée deux fois, sauf si le dictionnaire a changé entre-temps.
struct Case { x: int; y: int; }
class Compteur { let vus: int[int] = []; var fois: int = 0; method(int) note(k: int) { fois++; vus[k] = vus.get(k, 0) + 1; return vus[k]!; } }

method(int) deuxFois(d: int[int], k: int) {
    let a = d.get(k, -1);
    d.remove(k);
    let b = d.get(k, -1);
    d[k] = a + 5;
    return a * 100 + b * 10 + d.get(k, -1);
}
method(int) deuxNoms(d: int[int], e: int[int], k: int) {
    var s = 0;
    for (let i in 1..4) { s += d.get(k, 0); e[k] = i * 10; s += d.get(k, 0) * 2; if (i == 2) { e.clear(); } if (i == 3) { e[k + 1] = 1; } }
    return s;
}

method main() {
    let d: int[int] = [];
    var x = 7;
    for (let i in 1..5000) { x = x * 16807 % 2147483647; let k = x % 300 - 150; d[k] = d.get(k, 0) + 1; }
    var s = 0;
    for (let k, n in d) { s = (s * 31 + k * n) % 1000003; }
    println("${d.length} ${s} ${d[-150] ?? 0} ${d[149] ?? 0}");
    // Il grandit pendant que l'on cherche.
    let g: int[int] = [];
    for (let i in 0..<3000) {
        let avant = g.get(i / 2, -1);
        g[i] = i;
        if (avant != (if (i == 0) -1 else i / 2 * 2 + 1)) { println("faux ${i}"); }
        g[i] = g[i]! + g.length;
    }
    println("${g.length} ${g[0]!} ${g[2999]!}");
    println("${deuxFois([3: 4], 3)} ${deuxFois([3: 4], 9)}");
    let meme = [1: 1];
    println("${deuxNoms(meme, meme, 1)} ${deuxNoms([1: 1], [2: 2], 1)}");
    let c = Compteur { };
    println("${c.note(5) + c.note(5) * 10 + c.note(5) * 100} ${c.fois}");
    let mots: int[string] = [];
    for (let i in 1..2000) { let m = "m${i % 37}"; mots[m] = mots.get(m, 0) + i; if (i % 500 == 0) { mots.remove(m); } }
    println("${mots.length} ${mots["m0"] ?? 0} ${mots["m19"] ?? 0}");
    let cases: string[Case] = [];
    for (let i in 0..<60) { let k = Case { x: i % 5, y: i % 3 }; cases[k] = cases.get(k, "") + "${i % 10}"; }
    println("${cases.length} ${cases[Case { x: 4, y: 2 }] ?? "?"}");
    // Des clés qui tombent au même endroit, ou presque.
    let loin: int[int] = [];
    for (let i in 0..<64) { loin[1 << i] = i; loin[~(1 << i)] = -i; }
    s = 0;
    for (let i in 0..<64) { if (loin[1 << i] != i || loin[~(1 << i)] != -i) { println("faux ${i}"); } if (loin.remove(1 << i)) { s++; } }
    println("${loin.length} ${s}");
}
