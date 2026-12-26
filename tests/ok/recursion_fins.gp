// Ce qu'une méthode fait encore après s'être appelée elle-même : une addition simple peut se faire d'avance, le reste non.
method(int) deux(n: int) { if (n <= 0) { return 1; } let x = deux(n - 1); let z = x + 1; return z + x; }
method(int) perdu(n: int) { if (n <= 0) { return 1; } var s = perdu(n - 1); s = 3; return s; }
method(int) apres(n: int, k: int) { if (n <= 0) { return k; } var s = apres(n - 1, k + 1); var g = k; g = 1 << 40; s += g; g = 7; return s + g; }
method(int) somme(n: int) { if (n <= 0) { return 0; } var s = 5; let x = somme(n - 1); s = x + s; let z = s + 1; return z + s; }
method(int) param(n: int, k: int) { if (n <= 0) { return k; } return param(n - 1, k * 2) + k + n; }
method(int) copie(n: int) { if (n <= 0) { return 2; } var s = copie(n - 1); let t = s; s = n; return t + s; }
method(int) moins(n: int) { if (n <= 0) { return 2; } let x = moins(n - 1); return x + n + 3 + 0x7FFFFFFF + 0x123456789AB; }
struct Boite { a: int; b: int; }
method(int) boite(n: int, b: Boite) { if (n <= 0) { return b.a; } return boite(n - 1, Boite { a: b.b, b: b.a + n }) + b.b + (1 << 40); }
method(double) reel(n: int) { if (n <= 0) { return 0.1; } return reel(n - 1) + 0.1; }
method(string) mot(n: int) { if (n <= 0) { return "fin"; } return mot(n - 1) + "${n}"; }
method main() {
    println("${boite(7, Boite { a: 1, b: 2 })} ${reel(10)} ${mot(12)}");
    for (let n in [0, 1, 2, 5, 1005]) { println("${deux(n % 60)} ${perdu(n)} ${apres(n, 3)} ${somme(n % 60)} ${param(n % 50, 3)} ${copie(n)} ${moins(n)}"); } }
