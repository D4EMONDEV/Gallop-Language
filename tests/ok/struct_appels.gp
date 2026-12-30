// Une struct est donnée par son adresse : changer un de ses champs entre deux appels change le résultat du second.
struct P { x: int; y: int; z: int; t: int[3]; }
// Trop longue pour être recopiée, et elle ne change rien.
method(int) lit(p: P, n: int) {
    var s = 0;
    for (let i in 1..n) {
        s = s * 3 + p.x * i + p.y;
        if (s % 5 == 2) { s += p.z; }
        if (s % 7 == 3) { s ^= p.t[1]; }
        if (s % 11 == 4) { s -= p.t[0] * 5; }
        if (s % 13 == 6) { s = (s >> 1) + p.x; }
        if (s % 17 == 8) { s = s * 5 - p.y; }
    }
    return s;
}
method essai(n: int) {
    var p = P { x: 1, y: 2, z: 3, t: [4, 5, 6] };
    let a = lit(p, n); p.x = 2; let b = lit(p, n); p.t[1] = 50; let c = lit(p, n); let d = lit(p, n);
    println("${a} ${b} ${c} ${d}");
}
method(int) total(p: P) { return if (p.x <= 0) p.y else p.z + p.t[p.x % 3] * 3 + total(P { x: p.x - 1, y: p.y, z: p.z + p.t[1], t: p.t }) * 2 + p.y; }
method(int) lit2(p: P, n: int) { return if (n <= 0) p.x * 7 + p.y else p.z * n + lit2(p, n - 1) * 2 + lit2(p, n - 2); }
method(int) suite(g: int[8], n: int) { return if (n <= 0) g[0] else g[n % 8] * n + suite(g, n - 1) * 2 + suite(g, n - 3); }
// La même chose dans une boucle, où la struct change à chaque tour, ou seulement parfois.
method boucle(n: int) {
    var p = P { x: 1, y: 2, z: 3, t: [4, 5, 6] };
    var s = 0;
    for (let i in 1..n) { s = wrap(s * 31 + lit(p, 5)); if (i % 3 == 0) { p.y += i; } s ^= lit(p, 5); }
    for (let i in 1..n) { p.t[i % 3]--; s = wrap(s * 31 + lit(p, 5)); }
    println(s);
}
method main() {
    essai(4); essai(9); boucle(1); boucle(20);
    var p = P { x: 1, y: 2, z: 3, t: [4, 5, 6] };
    let a = total(p); p.x = 2; let b = total(p); p.t[1] = 50; let c = total(p);
    let d = lit2(p, 4); p.z = 9; let e = lit2(p, 4); p.x++; let f = lit2(p, 4);
    println("${a} ${b} ${c} ${d} ${e} ${f}");
    var g: int[8] = [1; 8]; var s = 0;
    for (let i in 0..<8) { let u = suite(g, 6); g[i] = i * 3; s = s * 7 + suite(g, 6) - u; g[(i + 1) % 8]++; s += suite(g, 6); }
    println(s);
    var o: P? = p; var k = 0;
    for (let i in 1..4) { if (let q = o) { k = k * 10 + lit2(q, 3); o = q with { z: i }; } k += lit2(o!, 3); }
    println(k);
}
