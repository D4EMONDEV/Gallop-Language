// De petites boucles dont le nombre de tours est connu, dans une plus grande : le compilateur écrit leurs tours l'un après l'autre. Voir compiler/m_turns.gp.
let COTE = 12;

struct Point { x: int; y: int; }

method(int) voisins(grille: bool[][], x: int, y: int) {
    var n = 0;
    for (let a in -1..1) {
        for (let b in -1..1) {
            if (a == 0 && b == 0) { continue; }
            let i = (y + a + COTE) % COTE;
            let j = (x + b + COTE) % COTE;
            if (grille[i][j]) { n++; }
        }
    }
    return n;
}

method(string) vie(tours: int) {
    var grille = (0..<COTE).map(y => (0..<COTE).map(x => (x * 7 + y * 3) % 5 == 0));
    for (let _ in 1..tours) {
        grille = (0..<COTE).map(y => (0..<COTE).map(x => {
            let n = voisins(grille, x, y);
            return n == 3 || n == 2 && grille[y][x];
        }));
    }
    return grille.map(ligne => ligne.map(b => if (b) "#" else ".").join("")).join("\n");
}

method(double[3][3]) produit(a: double[3][3], b: double[3][3]) {
    var c: double[3][3] = [[0.0; 3]; 3];
    for (let i in 0..<3) { for (let j in 0..<3) { for (let k in 0..<3) { c[i][j] += a[i][k] * b[k][j]; } } }
    return c;
}

// On en sort par break, par continue et par return, et le compteur sert encore après.
method(int) sorties(t: int[], cherche: int) {
    var total = 0;
    for (let depart in 0..<t.length) {
        var k = 0;
        while (k < 4) {
            if (depart + k >= t.length) { break; }
            if (t[depart + k] == cherche && k == 3) { return total * 1000 + depart * 10 + k; }
            k++;
            if (t[depart + k - 1] % 2 == 0) { continue; }
            total += k;
        }
        total += k * 100;
    }
    return total;
}

method(int) pas(t: int[]) {
    var s = 0;
    for (let x in t) {
        for (let i in 10..1 by -3) { s += x * i; }
        for (let i in 0..<6 by 2) { s ^= x << i; }
        for (let p in [Point { x: x, y: 1 }, Point { x: 2, y: x }]) { s += p.x * p.y; }
    }
    return s;
}

method main() {
    println(vie(9));
    var m: double[3][3] = [[1.0, 0.5, 0.0], [0.0, 1.0, 0.25], [0.5, 0.0, 1.0]];
    for (let _ in 1..5) { m = produit(m, m); }
    for (let ligne in m) { println(ligne.map(x => "${round(x)}").join(" ")); }
    let t = (1..40).map(i => i * i % 17);
    println("${sorties(t, 99)} ${sorties(t, 13)} ${pas(t)}");
}
