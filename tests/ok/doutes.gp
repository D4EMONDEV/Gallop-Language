// Ce qui est permis, mais ne fait sûrement pas ce que l'on croit. À côté, ce qui lui ressemble et ne mérite aucun avertissement.
struct Point { x: double; y: double; }
class Partie {
    var score: int = 0;
    var essais: int = 4;
    method(double) moyenne() { return score / essais; } //! Cette division entre deux int oublie ce qui est après la virgule. Solution : écris « double(score) / essais ».
    method(double) juste() { return double(score) / essais; }
    method(double) voulue() { return double(score / essais); }
    method remet() { this.score = score; } //! Cette ligne ne change rien : « this.score » y reçoit sa propre valeur.
}
let LARGEUR = 800;
method(double) aire(b: double, h: double) { return 1 / 2 * b * h; } //! Cette division entre deux int oublie ce qui est après la virgule. Solution : écris « 1.0 / 2 ».
method(double) moitie(n: int) { return if (n > 0) n / 2 else 0; } //! Cette division entre deux int oublie ce qui est après la virgule. Solution : écris « double(n) / 2 ».
method place(p: Point) { println(p); }
method main() {
    let p = Partie { score: 7 };
    p.remet();
    println("${p.moyenne()} ${p.juste()} ${p.voulue()} ${aire(2, 3)} ${moitie(3)}");
    let m: double = 7 / 2; //! Solution : écris « 7.0 / 2 ».
    let milieu: double = LARGEUR / 2;
    let exact: double = 6 / 2;
    place(Point { x: milieu / 2, y: p.score / 2 });
    println("${m} ${milieu} ${exact} ${p.score / 10 * 10}");
    println("${p.score / p.essais * 100} ${100 * p.score / p.essais}"); //! Solution : multiplie d'abord, « 100 * p.score / p.essais ».

    let n = p.score;
    if (n != 1 || n != 2) { println("toujours"); } //! Cette condition est toujours vraie : « n != 1 » ou « n != 2 », l'un des deux l'est forcément. Solution : pour qu'ils le soient tous les deux, écris « && ».
    if (n == 1 && n == 2) { println("jamais"); } //! Cette condition est toujours fausse : « n == 1 » et « n == 2 » ne sont jamais vrais ensemble.
    if (n < 0 && n > 120) { println("jamais"); } //! Cette condition est toujours fausse
    if (n > 0 || p.essais == 2 || n < 10) { println("toujours"); } //! Cette condition est toujours vraie : « n > 0 » ou « n < 10 »
    if (n > 3 && n < 4) { println("jamais"); } //! Cette condition est toujours fausse
    if (m > 3 && m < 4) { println("entre deux"); }
    if (n < 0 || n > 120) { println("en dehors"); }
    if (n >= 7 && n <= 7) { println("sept"); }
    if (n != 1 && n != 2 || n == 3) { println("ni un ni deux"); }
    if (p.score == p.score) { println("pareil"); } //! Cette comparaison est toujours vraie. Pourquoi : il y a la même chose des deux côtés.
    let rien = 0.0 / 0;
    if (rien != rien) { println("ce n'est pas un nombre"); }

    let t = [1, 2, 3, 4, 5, 6];
    for (let i in 0..<t.length) { if (i < t.length && t[i] % 2 == 0) { t.removeAt(i); } } //! Retirer un élément de « t » pendant qu'on le parcourt fait sauter le suivant.
    for (let x in t) { if (x == 5) { t.removeAt(0); break; } }
    for (let i in 0..<t.length) { if (t[i] == 1) { let x = t.removeAt(i); t.insert(0, x); } }
    for (let i in t.length - 1..0 by -1) { if (t[i] == 3) { t.removeAt(i); } }
    println(t);
    t.map(x => x * 2); //! « map » ne change pas le tableau, elle en donne un nouveau, et personne ne le garde.
    t.any(x => x > 2); //! « any » donne une réponse, et personne ne la lit.

    println(wrap(t.length * 31 + 1));
    println(wrap(t.length)); //! « wrap » ne sert à rien ici : il n'y a aucun calcul entre ses parenthèses.
}
