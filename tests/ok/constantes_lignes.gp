// Une constante dont les lignes n'ont pas la même longueur. On la lit sur place, et ce que l'on en garde est une copie : elle ne change jamais.
enum Dir { Nord, Est, Sud }

let ESCALIER = [[1], [2, 3], [4, 5, 6]];
let MOTS = [["un", "deux"], ["trois"], []];
let CARRE = [[1, 2], [3, 4]];                           // des lignes égales : toujours un int[2][2]
let PIECES = [[[0, 0], [1, 0]], [[0, 0], [1, 0], [2, 0]]];      // un int[2][][2]
let ARBRE = [[[1], [2, 3]], [[4]]];                     // un int[][][2]
let LIGNE = ESCALIER[2];                                // un int[3]
let LIENS: int[][3] = [[1, 2], [2], []];
let ROUTES = [[Dir.Nord], [Dir.Est, Dir.Sud]];
let PRIX = [[1.5], [2, 3.25]];
let SERIE = [[0; 3], [7; LIGNE.length - 1]];
let TOTAL = ESCALIER.length * 10 + ESCALIER[1].length + ESCALIER[1][1];
let AU_CHOIX = if (TOTAL > 3) [1, 2] else [1, 2, 3];

class Niveau {
    static let MURS = [["#"], ["#", "."]];
    static var essais: int[][2] = ESCALIER_COURT;
    let plan: int[][3] = ESCALIER;
    var lignes: int[][] = [];
}
let ESCALIER_COURT = [[8], [9, 9]];

method(int) somme(t: int[]) { var n = 0; for (let x in t) { n += x; } return n; }
method abîme(t: int[]) { t.push(99); t[0] = -1; }
method abîmeTout(t: int[][3]) { t[0].push(99); }
method(int[]) ligne(i: int) { return ESCALIER[i]; }
method(int[][3]) tout() { return ESCALIER; }

method lire() {
    println(ESCALIER);
    println("${MOTS} ${CARRE} ${LIGNE} ${LIENS} ${ROUTES} ${PRIX} ${SERIE}");
    println(PIECES);
    println(ARBRE);
    println("${TOTAL} ${AU_CHOIX} ${Niveau.MURS} ${Niveau.MURS[1][1]}");
    for (let i, l in ESCALIER) { println("${i} : ${l.length} ${l[l.length - 1]} ${l.sum()} ${somme(l)}"); }
    for (let a in ARBRE) { for (let b in a) { for (let x in b) { printf("${x} "); } } }
    println("");
    var n = 0;
    for (let i in 0..<ESCALIER.length) { for (let j in 0..<ESCALIER[i].length) { n = n * 10 + ESCALIER[i][j]; } }
    println(n);
    println("${ESCALIER.contains([2, 3])} ${ESCALIER[1] == [2, 3]} ${ESCALIER.flatten()} ${MOTS[0].join("-")} ${ESCALIER[2].map(x => x * 2)}");
    println("${ESCALIER.map(l => l.length)} ${ESCALIER.filter(l => l.length > 1)} ${ESCALIER.any(l => l.contains(5))} ${MOTS[2].length}");
    println([0] + ESCALIER[1]);
}

method garder() {
    let a = ESCALIER[1];            // seulement lue
    println(a);
    let b = ESCALIER[1];
    b.push(4);
    b[0] = 20;
    println("${b} ${ESCALIER[1]}");
    let c = ESCALIER[1];
    let d = c;                      // le même tableau que c, qui n'est donc plus celui de la constante
    d.push(5);
    println("${c} ${d} ${ESCALIER[1]}");
    var tout = ESCALIER;
    tout[0].push(7);
    tout[1] = [0];
    println("${tout} ${ESCALIER}");
    for (let l in ESCALIER) { l.push(0); l.sort(); println(l); }
    for (let l in ARBRE) { for (let m in l) { m.clear(); } println(l); }
    println("${ESCALIER} ${ARBRE}");
    let copie = ARBRE;
    copie[0][1][0] = 77;
    println("${copie} ${ARBRE}");
}

method donner() {
    abîme(ESCALIER[2]);
    abîmeTout(ESCALIER);
    let l = ligne(2);
    l.reverse();
    let t = tout();
    t[2].clear();
    println("${l} ${t} ${ESCALIER}");
    let liste: int[][] = [];
    liste.push(ESCALIER[0]);
    for (let x in ESCALIER) { liste.push(x); }
    liste[0].push(1);
    liste[3].pushAll(ESCALIER[1]);
    println("${liste} ${ESCALIER}");
    let changer = () => { let m = ESCALIER[0]; m.push(3); return m; };
    println("${changer()} ${changer()}");
    let vue = ESCALIER[1];
    let voir = () => vue;           // une fonction peut la rendre à quelqu'un d'autre
    voir().push(6);
    println("${vue} ${ESCALIER[1]}");
    let choix = if (l.length > 1) ESCALIER[0] else ESCALIER[1];
    choix.push(2);
    let par = ["a": ESCALIER[0]];
    par["a"]!.push(12);
    println("${choix} ${par} ${ESCALIER[0]}");
    let n = Niveau { };
    n.plan[1].push(5);
    n.lignes = [ESCALIER[0], ESCALIER[0]];
    n.lignes[0].push(6);
    Niveau.essais[0].push(5);
    println("${n.plan} ${n.lignes} ${Niveau.essais} ${ESCALIER_COURT} ${Niveau { }.plan}");
    println("${ESCALIER.find(x => x.length == 2)!} ${ESCALIER.last()} ${ESCALIER[2].slice(1, 3)} ${ESCALIER.copy()}");
    let trouvée = ESCALIER.find(x => x.length == 2)!;
    trouvée.push(1);
    println(ESCALIER[1]);
}

method main() {
    lire();
    garder();
    donner();
    println(ESCALIER);
}
