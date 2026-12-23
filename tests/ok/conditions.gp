// « if » comme valeur : if (condition) valeur else valeur
enum Forme { Point, Cercle(rayon: double) }
struct P { x: int; y: double; }

class Joueur {
    let nom: string;
    var pv: int = 3;
    var ami: Joueur?;
    method(string) etat() { return if (pv > 0) nom else "KO"; }
}

class Taille {
    let mot: string;
    constructor(n: int) { this.mot = if (n > 9) "grand" else "petit"; }
}

method(int) zero(x: int?) { return if (x != null) x else 0; }
method(int) un(x: int?) { return if (x == null) 1 else x + 1; }

method(string) note(score: int) {
    return if (score >= 16) "A"
        else if (score >= 10) "B"
        else "C";
}

method(bool) dit(texte: string, valeur: bool) {
    printf("<${texte}>");
    return valeur;
}

method(Joueur) cree(nom: string) { return Joueur { nom: nom }; }

method f(d: double) { println("double ${d}"); }
method f(s: string) { println("texte ${s}"); }

method main() {
    for (let n in [0, 1, 2]) { println("${n} ${if (n > 1) "points" else "point"}"); }
    println("${zero(null)} ${zero(4)} ${un(null)} ${un(4)}");
    println([18, 12, 3].map(n => note(n)).join(""));

    // Le type commun aux deux valeurs, ou celui que le contexte attend.
    let a = if (true) 1 else 2.5;
    let b: float = if (false) 1 else 2.5;
    let c = if (zero(1) == 1) null else 5;
    let d: int? = if (true) (if (true) null else null) else 3;
    let e: int[] = if (false) [1] else [];
    let g: (int) => int = if (true) x => x + 1 else x => x * 2;
    println("${a} ${b} ${c == null} ${d == null} ${e.length} ${g(5)}");
    f(if (true) 1 else 2);
    f(if (true) "x" else "y${1}");
    println(1 + (if (true) 2 else 3) * 2);
    println(if (false) 1 else 2 + 3); // le else prend tout ce qui suit

    // Une seule des deux valeurs est évaluée.
    if (if (dit("a", false)) dit("b", true) else dit("c", true)) { println(" ok"); }
    var i = 0;
    while (if (i < 3) dit("w", true) else false) { i += if (i == 0) 2 else 1; }
    println(" ${i}");

    let joueurs = [Joueur { nom: "Ana" }, Joueur { nom: "Bob", pv: 0 }];
    println(joueurs.map(j => if (j.pv > 0) j.nom + "!" else "KO").join(", "));
    println(joueurs.map(j => j.etat()).join(", "));
    (if (i > 100) joueurs[1] else joueurs[0]).pv = 9;
    joueurs[0].ami = if (i == 3) joueurs[1] else null;
    println("${joueurs[0].pv} ${joueurs[0].ami!.nom} ${Taille(3).mot} ${Taille(30).mot}");

    let p = if (i == 3) P { x: 1, y: 2.0 } else P { x: 2, y: 3.0 };
    let forme = if (i == 0) Forme.Point else Forme.Cercle(1.5);
    println("${p.x} ${match (forme) { Point => 0.0; Cercle(r) => if (r > 1) r else 1; }}");
    println(match (i) { 3 => if (i > 2) "trois" else "?"; else => "non"; });

    // Les objets créés seulement pour calculer une des valeurs sont libérés avec elle.
    var total = 0;
    for (var k = 0; k < 3; k++) {
        total += (if (cree("a${k}").nom == "a1") cree("b${k}").nom + "c" else cree("d").nom).length;
    }
    println(total);
}
