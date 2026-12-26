// À la taille maximale : une quinzaine de copies tiennent ensemble sur la pile.
struct G { v: int[16384]; }
method(G) fait(k: int) { return G { v: [k; 16384] }; }
method(int) somme(g: G) { var s = 0; for (let x in g.v) { s += x; } return s; }
method main() {
    var a = fait(1); var b = fait(2); var c = fait(3);
    let l = [a, b, c];
    var d = a.v.map(x => x + 1);
    d.sortBy(x => -x);
    a.v[5] = 7;
    let f = () => { a.v[6] = d[0]; return somme(a); };
    println("${somme(a) + somme(b) + somme(c)} ${l.length} ${f()} ${somme(l[2])}");
    println("${somme(fait(1)) + somme(fait(2)) + somme(fait(3)) + somme(fait(4)) + somme(fait(5)) + somme(fait(6))}");
}
