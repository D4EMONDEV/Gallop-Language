// Une fonction qui finit par s'appeler elle-même recommence à son début au lieu de s'appeler : le résultat ne change pas, quel que soit le
// nombre d'appels.
class Maillon { let v: int; var suite: Maillon? = null; }

method(int) somme(n: int, total: int) { return if (n == 0) total else somme(n - 1, total + n); }
method(int) compte(n: int) { if (n == 0) { return 0; } return 1 + compte(n - 1); }
method(int) impairs(n: int) { if (n <= 0) { return n; } return impairs(n - 2) + n; }
method(int) moins(n: int) { if (n == 0) { return 100; } return n - moins(n - 1); }              // l'ordre compte : reste un vrai appel
method(int) echange(n: int, a: int, b: int) { return if (n == 0) a * 1000 + b else echange(n - 1, b, a + 1); }
method(int) tourne(n: int, a: int, b: int, c: int) { return if (n == 0) a * 100 + b * 10 + c else tourne(n - 1, c, a, b); }
method(int) pgcd(a: int, b: int) { return if (b == 0) a else pgcd(b, a % b); }
method(double) moitie(n: int, x: double) { return if (n == 0) x else moitie(n - 1, x / 2 + 1); }
method(double) ajoute(n: int) { return if (n == 0) 0.1 else ajoute(n - 1) + 0.1; }              // l'ordre des additions change le résultat
method(double) empile(n: int, x: double) { let y = x / 3; if (n == 0) { return 1e16; } return y + empile(n - 1, x + 1); }
method(int) longueur(m: Maillon?) { if (m == null) { return 0; } return 1 + longueur(m.suite); }
method(int) total(m: Maillon?) { if (m == null) { return 0; } return m.v + total(m.suite) + 1; }
method(int?) trouve(t: int[], x: int, i: int) { if (i == t.length) { return null; } if (t[i] == x) { return i; } return trouve(t, x, i + 1); }
method(string) repete(n: int, s: string) { return if (n == 0) s else repete(n - 1, s + "ab"); }
method range(n: int, t: int[]) { if (n == 0) { return; } t.push(n); range(n - 1, t); }
method(bool) estPair(n: int) { return if (n == 0) true else if (n == 1) false else estPair(n - 2); }
method(int) syracuse(n: int, pas: int) { if (n == 1) { return pas; } if (n % 2 == 0) { return syracuse(n / 2, pas + 1); } return syracuse(3 * n + 1, pas + 1); }
method(int) fib(n: int) { return if (n < 2) n else fib(n - 1) + fib(n - 2); }
// La même question, avec une variable qui a peut-être changé entre-temps.
method(int) selon(k: int) { var n = 10 + k; let a = fib(n); if (k % 2 == 0) { n -= 3; } return a * 1000 + fib(n); }
method(int) ack(m: int, n: int) { return if (m == 0) n + 1 else if (n == 0) ack(m - 1, 1) else ack(m - 1, ack(m, n - 1)); }
method(int) deux(n: int) { if (n <= 1) { return n; } let g = deux(n / 2); return g + deux(n - n / 2); }

method main() {
    for (let n in [0, 1, 2, 998, 999, 1000, 1001, 1002, 1999, 2000, 2001, 3001, 50000]) {
        let faux = somme(n, 0) != n * (n + 1) / 2 || compte(n) != n || estPair(n) != (n % 2 == 0);
        printf("${impairs(n)} ${moins(n)} ${echange(n, 1, 2)} ${tourne(n, 1, 2, 3)}${if (faux) " FAUX" else ""} | ");
    }
    println("");
    println("${pgcd(1071, 462)} ${pgcd(17, 0)} ${moitie(3000, 5)} ${moitie(3, 5)} ${ajoute(10)} ${ajoute(1500)} ${empile(50, 1) - 1e16}");
    var m: Maillon? = null;
    for (let i in 1..2500) { m = Maillon { v: i, suite: m }; }
    println("${longueur(m)} ${total(m)} ${longueur(null)}");
    println("${trouve([4, 5, 6], 6, 0) ?? -1} ${trouve([4, 5, 6], 7, 0) ?? -1} ${repete(3, "x")} ${repete(1200, "").length}");
    println([0, 1, 2, 3].map(k => selon(k)));
    let t: int[] = [];
    range(1003, t);
    println("${t.length} ${t[0]} ${t.last()}");
    println("${syracuse(27, 0)} ${syracuse(837799, 0)} ${fib(22)} ${ack(2, 9)} ${ack(3, 4)} ${deux(1000)}");
}
