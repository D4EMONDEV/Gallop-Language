// « == » entre tableaux, entre dictionnaires, et entre valeurs qui en contiennent : c'est le contenu qui compte.
class Chien { let nom: string; }
struct Point { x: int; y: int; }
struct Equipe { nom: string; scores: int[]; places: int[string]; }
struct Case { ligne: int; colonne: int; }
struct Dossier { nom: string; contenu: Dossier[]; }
enum Arbre { Feuille(n: int), Branche(fils: Arbre[]) }
enum Json { Rien, Nombre(n: double), Texte(s: string), Liste(l: Json[]), Objet(o: Json[string]) }

let MEMES = [1, 2] == [1, 2];
let AUTRES = "${[1, 2] == [1]} ${["a"] != ["a", "b"]} ${[1.5, 2] == [1.5, 2.0]} ${[[1], [2, 3]] == [[1], [2, 4]]}";

method tableaux() {
    let a = [1, 2, 3];
    let b = [1, 2, 3];
    let c = a;
    println("${a == b} ${a != b} ${a == c} ${a == [3, 2, 1]} ${a == [1, 2]} ${[1, 2] == a} ${a == [1, 2, 3, 4]}");
    b.push(4);
    println("${a == b} ${a == b.slice(0, 3)}");
    c[0] = 9;
    println("${a == c} ${a == [9, 2, 3]}");
    println("${"a,b".split(',') == ["a", "b"]} ${["a" + "b"] == ["ab"]} ${["a"] == ["b"]}");
    println("${[1, 3] == [2, 3]} ${[1, 2] == [1, 3]} ${["a", "z"] == ["b", "z"]}");
    println("${[true, false] == [true, false]} ${['a', 'é'] == ['a', 'e']}");
    println("${[[1], [2, 3]] == [[1], [2, 3]]} ${[[1], [2, 3]] == [[1, 2], [3]]} ${[0; 3] == [0, 0, 0]}");
    println("${[1, null] == [1, null]} ${[1, null] == [1, 0]} ${[null, "a"] == [null, "a" + ""]} ${["a", null] == [null, "a"]}");
}

// Le tableau écrit sur place prend le type de l'autre.
method litteraux(d: double[], n: int?[], vide: string[], rien: int[string]) {
    println("${d == [1, 2]} ${[1, 2] == d} ${d == [1, 2.5]} ${n == [1, 2]} ${[1, 2] == [1.0, 2.0]}");
    println("${vide == []} ${[] == vide} ${[] != vide} ${rien == []} ${["a": 1] == rien} ${vide == (if (d.length > 5) ["a"] else [])}");
}

method dictionnaires() {
    let a = ["Zoé": 12, "Max": 9];
    let b = ["Max": 9, "Zoé": 12];
    println("${a == b} ${a != b} ${a == a.copy()} ${a == ["Zoé": 12]} ${["Zoé": 12] == a} ${a == ["Zoé": 12, "Luc": 9]}");
    b["Max"] = 10;
    println("${a == b}");
    b.remove("Max");
    println("${a == b} ${b == ["Zoé": 12]} ${["Zoé": 12] == b}");
    b["Max"] = 9;
    println("${a == b}");
    let c = ["x": 1, "y": 2, "z": 3];
    c.remove("x");                                      // sa place reste vide
    println("${c == ["y": 2, "z": 3]} ${c == ["y": 2, "z": 4]} ${["y": 2, "z": 4] == c} ${["y": 1, "z": 3] == c}");
    println("${[1: 'a', -2: 'b'] == [-2: 'b', 1: 'a']} ${[true: 1.5] == [true: 1.5]} ${[true: 1.5] == [false: 1.5]}");
    let p = [Point { x: 1, y: 2 }: ["a"], Point { x: 2, y: 1 }: []];
    println("${p == [Point { x: 2, y: 1 }: [], Point { x: 1, y: 2 }: ["a"]]} ${p == [Point { x: 1, y: 1 }: ["a"], Point { x: 2, y: 1 }: []]}");
    let n: int?[string] = ["a": null];
    println("${n == ["a": null]} ${n == ["b": null]} ${n == ["a": 0]}");     // une clé absente n'est pas une valeur null
}

// Des types que le programme ne fait que comparer.
method rares(a: bool[]?, b: char[][string]?, c: int[Case], d: int[Case]) {
    println("${a != null && [a] == [a]} ${b != null && [b] == [b]} ${c == d}");
}

method contenus() {
    let a = Equipe { nom: "Bleus", scores: [3, 1], places: ["Zoé": 1] };
    let b = Equipe { nom: "Bleus", scores: [3, 1], places: ["Zoé": 1] };
    println("${a == b} ${[a].contains(b)} ${[a].indexOf(b) ?? -1}");
    b.scores.push(2);
    println("${a == b} ${[a].contains(b)}");
    let f = Arbre.Branche([Arbre.Feuille(1), Arbre.Branche([])]);
    println("${f == Arbre.Branche([Arbre.Feuille(1), Arbre.Branche([])])} ${f == Arbre.Branche([Arbre.Feuille(1)])}");
    let j = Json.Objet(["a": Json.Liste([Json.Nombre(1), Json.Rien]), "b": Json.Texte("x")]);
    println("${j == Json.Objet(["b": Json.Texte("x"), "a": Json.Liste([Json.Nombre(1), Json.Rien])])} ${j == Json.Objet(["a": Json.Rien])}");
    let g: int[][2] = [[1], [2, 3]];
    println("${g == [[1], [2, 3]]} ${g == [[1], [3, 2]]} ${[[1, 2], [3]].contains([3])} ${[[1, 2], [3]].contains([1])}");
    let rex = Chien { nom: "Rex" };
    println("${[rex] == [rex]} ${[rex] == [Chien { nom: "Rex" }]}");           // deux objets différents
}

// Les deux côtés sont calculés, puis comparés tout de suite : ce qui suit ne change plus rien au résultat.
method ordre() {
    let t = [1];
    let grandit = (n: int) => { t.push(n); return t.length; };
    let change = () => { t.push(5); return t; };
    println("${t == [1]} ${grandit(2)} ${t == [1]} ${t == [1, 2]}");
    println("${t == change()} ${[1, 2] == change()} ${t.length}");
    let memes = t == [1, 2, 5, 5];
    t.pop();
    println("${memes} ${t.length > 5 && t == change()} ${t.length < 5 && t == change()} ${t.length}");
    var tours = 0;
    while (t != [1]) { t.pop(); tours++; }
    println(tours);
}

method facultatifs(a: int[]?, b: int[]?) {
    println(if (a != null && b != null) a == b else (a == null) == (b == null));
    println((a ?? []) == (b ?? []));
}

// Des villes toutes voisines les unes des autres : chaque paire de tableaux n'est comparée qu'une fois.
method(Dossier[]) carte(taille: int, dernier: string) {
    let villes: Dossier[] = [];
    for (let i in 1..taille) { villes.push(Dossier { nom: if (i == taille) dernier else "ville ${i}", contenu: [] }); }
    for (let v in villes) { for (let w in villes) { v.contenu.push(w); } }
    return villes;
}
method graphes() {
    let a = carte(60, "Lyon");
    let b = carte(60, "Lyon");
    let c = carte(60, "Lille");
    println("${a == b} ${a == c} ${[c, b].contains(a)} ${[c, b].indexOf(a) ?? -1}");
    for (let villes in [a, b, c]) { for (let v in villes) { while (v.contenu.length > 0) { v.contenu.pop(); } } }
}

// Un tableau peut se contenir lui-même. nan est différent de tout, même dans un même tableau.
method extremes() {
    let x: Dossier[] = [];
    let y: Dossier[] = [];
    let z: Dossier[] = [];
    x.push(Dossier { nom: "a", contenu: x });
    y.push(Dossier { nom: "a", contenu: z });
    z.push(Dossier { nom: "a", contenu: y });
    println("${x == x} ${x == y} ${y == z} ${z == x}");
    z.push(Dossier { nom: "b", contenu: [] });
    println("${x == y} ${y == z}");
    z.pop();
    z[0] = Dossier { nom: "b", contenu: y };
    println("${x == y} ${y == x} ${x == z}");           // x revient à chaque tour, mais pas à côté du même
    var chaine: Dossier[] = [Dossier { nom: "fin", contenu: [] }];
    for (let i in 1..300) { chaine = [Dossier { nom: "b", contenu: chaine }]; }
    let boucle: Dossier[] = [];
    boucle.push(Dossier { nom: "b", contenu: boucle });
    println("${boucle == chaine} ${chaine == boucle}"); // la différence est tout au bout
    boucle.pop();
    for (let t in [x, y, z]) { while (t.length > 0) { t.pop(); } }  // plus de cycle : tout peut disparaître
    println("${x == y}");
    let nan = 0.0 / 0.0;
    let d = [nan];
    let m = ["a": nan];
    println("${m == m} ${m != m}");
    println("${d == d} ${d != d} ${[0.0] == [-0.0]} ${[d] == [d]} ${["a": nan] == ["a": nan]}");
    var profond = Arbre.Feuille(1);
    var autre = Arbre.Feuille(1);
    for (let i in 1..5000) { profond = Arbre.Branche([profond]); autre = Arbre.Branche([autre]); }
    println("${profond == autre}");
}

method main() {
    println("${MEMES} ${AUTRES}");
    tableaux();
    litteraux([1.0, 2.0], [1, 2], [], []);
    dictionnaires();
    rares(null, null, [], []);
    contenus();
    ordre();
    facultatifs([1], [1]);
    facultatifs(null, null);
    facultatifs(null, []);
    graphes();
    extremes();
}
