// Le nombre d'un « int? » qui vaut null n'est jamais écrit : le recopier, même dans une boucle, ne doit rien lire hors du programme.
struct Q { x: int; y: int; }
struct P { a: int; b: int; t: int[4]; q: Q; }
class N {
    var v: int; var w: int; var p: P; let t: int[]; let d: int[int]; var suite: N?;
    method(int) lit(k: int) { return v * k + p.t[k & 3] + t.length; }
}
method(P) neuf(k: int) { return P { a: k, b: k + 1, t: [k, 2, 3, k * 5], q: Q { x: 7, y: k } }; }
method(N) objet(k: int, suite: N?) { return N { v: k, w: k * 3, p: neuf(k), t: [k, 1, 4, 1, 5], d: [1: k, 2: 20], suite: suite }; }
method(int) calcul(p0: N, p1: double) {
    var somme = 41;
    somme = somme * 7 + zero(p0.suite);
    if (somme > somme) { //! Cette comparaison est toujours fausse.
        var i1 = 2;
        while (i1 > 0 && (p0.suite?.v ?? somme) >= p0.lit(somme) || somme % 3 == 2) {
        }
    } else {
        var c3: N? = p0; var i2 = 0;
        while (c3 != null && i2 < 4) {
            i2++;
            if ((c3!.suite?.v ?? somme) > (somme % 3) && somme % 3 == 1) { return somme ^ (p0.suite?.v ?? somme); }
        }
    }
    return somme ^ p0.v;
}
method(int) zero(p0: N?) {
    var somme = 11;
    return somme ^ somme;
}
method(int) premier(t: int[], n: int) {
    var trouve: int? = null; var avant: int? = null;
    for (let x in t) { avant = trouve; if (x > n) { trouve = x; } }
    return (trouve ?? -1) * 100 + (avant ?? -2);
}
method main() {
    let a = objet(1, null); let b = objet(2, a); let t = b.t; let u = [9, 8, 7, 6]; let d = a.d; let g = ["a": 1];
    println("calcul : ${calcul(b, 0.5)}");
    println("${premier([1, 5, 9], 4)} ${premier([1, 5, 9], 20)} ${premier([], 0)} ${premier([7], 1)}");
}
