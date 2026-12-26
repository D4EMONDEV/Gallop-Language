// Ce qu'une boucle relit à chaque tour peut avoir changé, par un autre chemin : rien ne doit être gardé à tort.
class Boite {
    var valeur: int = 0;
    var suite: Boite? = null;
    var liste: int[] = [];
    var point: Point = Point { x: 1, y: 2 };
    static var total: int = 0;

    method ajoute(n: int) { valeur += n; Boite.total += n; liste.push(n); }
    method(int) lit() { return valeur; }
}
struct Point { x: int; y: int; }
struct Grille { cases: int[3][3]; nom: string; }

method agrandit(t: int[]) { t.push(t.length); }
method(int) longueur(t: int[]) { return t.length; }

// Ne change rien : la même question deux fois de suite n'est posée qu'une fois, sauf si la réponse a pu changer.
method(int) position(t: int[], x: int) { for (let i, y in t) { if (y == x) { return i; } } return -1; }
method(int) parcourt(b: Boite?) { if (b == null) { return 0; } return b.valeur + 2 * parcourt(b.suite); }

method main() {
    // La longueur change pendant la boucle.
    let t = [1, 2, 3];
    var i = 0;
    while (i < t.length) { if (t.length < 9) { t.push(t[i] * 2); } i++; }
    println(t);
    var n = 0;
    while (longueur(t) < 12) { agrandit(t); n += t.length; }
    println("${n} ${t.length}");

    // Deux noms pour le même tableau.
    let a = [1, 1, 1, 1, 1, 1]; let b = a;
    for (let k in 1..<b.length) { b[k] = a[k - 1] + a[k]; a[0] += b[k]; }
    println(a);
    var somme = 0;
    for (let k in 0..<6) { somme += a[0]; b[0] = k; }
    println(somme);

    // La variable désigne un autre tableau en cours de route.
    var u = [10, 20, 30]; let v = [1, 2, 3, 4];
    somme = 0;
    for (let k in 0..2) { somme += u[k]; if (k == 0) { u = v; } }
    println("${somme} ${u.length}");

    // Le même objet sous deux noms, et une struct rangée dedans.
    let o = Boite { }; let p = o; let q = Boite { };
    somme = 0;
    for (let k in 1..5) {
        o.valeur += k; somme += p.valeur; p.valeur++;
        q.valeur = somme; somme += o.valeur;
        o.point.x += p.point.y; p.point = Point { x: o.point.x, y: o.point.y + 1 };
        somme += o.point.x * p.point.y;
    }
    println("${somme} ${o.valeur} ${q.valeur} ${o.point} ${p.point}");

    // Une méthode change ce que la boucle lit.
    somme = 0;
    for (let k in 1..4) { somme += o.valeur + Boite.total + o.liste.length; o.ajoute(k); somme += o.lit() + Boite.total; }
    println("${somme} ${Boite.total} ${o.liste}");
    var compte = 0;
    let plus = () => { compte++; };
    for (let _ in 1..5) { let avant = compte; plus(); somme += compte - avant + compte; }
    println("${somme} ${compte}");

    // Un tableau de tableaux dont on échange les lignes.
    let m = [[1, 2, 3], [4, 5, 6]];
    somme = 0;
    for (let k in 0..<4) {
        for (let j in 0..<3) { somme = somme * 3 + m[0][j] - m[1][j]; m[1][j]++; }
        let ligne = m[0]; m[0] = m[1]; m[1] = ligne;
        if (k == 2) { m[0] = [7, 7, 7]; }
    }
    println("${somme} ${m}");

    // Un tableau fixe, vu en entier pendant qu'on le remplit.
    var g = Grille { cases: [[1, 2, 3], [4, 5, 6], [7, 8, 9]], nom: "g" };
    somme = 0;
    for (let k in 0..2) {
        for (let j in 0..2) { somme += g.cases[k].sum() + g.cases[j][k]; g.cases[k][j] += j; }
        let copie = g; g.cases[0][0]++; somme += copie.cases[0][0] - g.cases[0][0];
    }
    println("${somme} ${g}");

    // Deux fois la même question.
    let w = [5, 6, 7]; let deux = Boite { valeur: 1, suite: Boite { valeur: 2 } };
    somme = 0;
    for (let k in 0..2) {
        let avant = position(w, 7); w[k] = 7; let apres = position(w, 7);
        let ici = parcourt(deux); deux.valeur += 3; let puis = parcourt(deux); deux.suite!.valeur = k;
        somme = somme * 10 + avant - apres + (puis - ici) * 100 + parcourt(deux);
    }
    println(somme);

    // Un texte qui s'allonge.
    var s = "é";
    while (s.length < 8) { s += "${s.length}"; }
    println(s);

    // Des fiches : une copie n'est pas l'original.
    let points = [Point { x: 1, y: 1 }, Point { x: 2, y: 2 }];
    somme = 0;
    for (let k in 0..3) { let c = points[k % 2]; points[k % 2].x += 10; somme += c.x * 100 + points[k % 2].x; }
    println("${somme} ${points}");
}
