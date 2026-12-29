// Des suites dont la dernière valeur compte, jusqu'aux deux bouts des entiers.
let GRAND = 9223372036854775807;
let PETIT = -9223372036854775807 - 1;

method(int) tours(a: int, b: int) { var n = 0; for (let i in a..b) { n++; if (n > 100) { break; } } return n; }
method(int) toursSans(a: int, b: int) { var n = 0; for (let i in a..<b) { n++; if (n > 100) { break; } } return n; }
method(int) dernier(a: int, b: int) { var d = 0; for (let i in a..b) { if (i % 2 == 0) { continue; } d = i; } return d; }
method(int) avant(n: int) { var s = 0; for (let i in 0..n - 1) { s += i; } return s; }

method remplis(t: int[], n: int) { for (let i in 0..n - 1) { t[i] = i * 10; } }
method recule(t: int[], n: int) { var i = 0; while (i <= n - 2) { t[i] = t[i + 1]; i++; } println("arrivé à ${i}"); }
method decale(a: int[], b: int[]) { var avant = 0; for (let i in 0..<a.length) { b[i] = avant; avant = a[i]; } }

method main() {
    println("${tours(1, 10)} ${tours(5, 5)} ${tours(5, 4)} ${tours(0, PETIT)} ${tours(GRAND, PETIT)}");
    println("${tours(GRAND - 2, GRAND)} ${tours(GRAND, GRAND)} ${tours(PETIT, PETIT)} ${tours(PETIT, PETIT + 3)} ${tours(PETIT, GRAND)}");
    println("${toursSans(GRAND - 2, GRAND)} ${toursSans(PETIT, PETIT)} ${toursSans(3, 3)}");
    println("${dernier(1, 10)} ${dernier(GRAND - 1, GRAND)}");
    println("${avant(0)} ${avant(1)} ${avant(100)} ${avant(-3)}");
    var n = 0;
    for (let i in 9223372036854775805..9223372036854775807) { n++; println(i); }
    for (let c in 'a'..'e') { printf(c); }
    println(" ${n}");
    let t = [0; 11].copy(); let u = [0; 11].copy();
    remplis(t, 11); println(t); remplis(t, 0); remplis(t, -5);
    recule(t, 11); println(t);
    recule(t, 1); recule(t, 0);
    decale(t, u); println(u);
}
