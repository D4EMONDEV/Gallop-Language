// De petites boucles sur des tableaux, que le compilateur fait avancer deux éléments à la fois : compiler/m_pairs.gp.
method melange(a: double[], b: double[], c: double[]) { for (let i in 0..<a.length) { c[i] = a[i] * 0.3 + b[i] * 0.7; } }
method recopie(a: int[], b: int[], n: int) { for (let i in 0..<n) { b[i] = a[i + 1] - a[i]; } }
method suivant(t: int[]) { for (let i in 1..<t.length) { t[i] += t[i - 1]; } }
method avance(t: int[]) { for (let i in 0..<t.length - 1) { t[i] = t[i + 1] * 10; } }
method vers(a: int[], b: int[]) { for (let i in 0..<min(a.length, b.length) - 1) { b[i + 1] = a[i] + 1; } }

struct Point { x: double; }
class Bac { let t: int[]; var fois: int = 3; method remplis() { for (let i in 0..<t.length) { t[i] = i * 8 + fois; } } }

method main() {
    // Toutes les tailles, de rien à plusieurs groupes de quatre.
    for (let n in 0..13) {
        let a = (0..<n).map(i => double(i) + 0.1);
        let b = (0..<n).map(i => 1.0 / double(i + 1));
        let c = [0.0; n];
        melange(a, b, c);
        println(c);
        let t = (0..<n).map(i => i * i);
        var total = 1;
        var reste = 0;
        for (let x in t) { total += x; reste ^= x; }
        for (let i in 0..<n) { total -= i; }
        println("${n} : ${total} ${reste}");
    }

    // Deux fois le même tableau : chaque tour voit ce que le précédent a écrit.
    let t = (1..11).map(x => x);
    suivant(t); println(t);
    avance(t); println(t);
    vers(t, t); println(t);
    let u = [0; 11];
    recopie(t, u, 10); println(u);
    recopie(u, u, 10); println(u);
    vers(t, u); println(u);

    // Un nombre à virgule s'ajoute toujours dans l'ordre, au dernier chiffre près.
    var somme = 0.0;
    for (let x in [0.1, 0.2, 0.3, 1e17, 0.4, -1e17, 0.5, 0.6, 0.7]) { somme += x; }
    println(somme);

    // Le début, la fin et le milieu d'un tableau.
    for (let i in 3..<8) { u[i] = -u[i]; }
    println(u);

    // Ce qui n'est pas un nombre, comme 0 / 0, et les infinis.
    let r = [0.0, -0.0, 1.0, -1.0, 4.0, 0.25, 1e308, -1e308, 2.0];
    let s = [0.0; 9];
    for (let i in 0..<9) { s[i] = sqrt(r[i]); } println(s);
    for (let i in 0..<9) { s[i] = r[i] / r[0]; } println(s);
    for (let i in 0..<9) { s[i] = -abs(r[i]) * 10.0; } println(s);

    // Des struct d'un seul nombre, le tableau d'un objet, une ligne d'un tableau de tableaux.
    let points = (0..<9).map(i => Point { x: double(i) });
    for (let i in 0..<points.length) { points[i].x += 0.5; }
    println(points);
    let bac = Bac { t: [0; 9] };
    bac.remplis(); println(bac.t);
    let grille = (0..<3).map(_ => (0..<9).map(i => i));
    for (let y in 0..<3) { for (let x in 0..<9) { grille[y][x] = grille[(y + 1) % 3][x] * 2 + y; } }
    println(grille);

    // De grands nombres, qui dépassent exprès ce que contient un int.
    let g = (0..<9).map(i => 9223372036854775807 - i);
    for (let i in 0..<9) { g[i] = wrap(~g[i] * 10 + (g[i] >>> 60) - (g[i] << 2)); }
    println(g);
}
