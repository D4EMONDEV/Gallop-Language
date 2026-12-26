// Le type commun à des tableaux et des dictionnaires écrits sur place se cherche dans tout leur contenu :
// [null] et [1] donnent int?[], dans n'importe quel ordre et à n'importe quelle profondeur.

struct Grille { cases: int?[][]; }
enum Reponse { Rien, Lignes(t: int?[][]) }

interface Animal { method(string) toString(); }
class Chat implements Animal { method(string) toString() { return "chat"; } }
class Chien implements Animal { method(string) toString() { return "chien"; } }

method affiche(t: int?[][]) { println(t); }
method(int?[][]) renvoie() { return [[1], [null]]; }

method avecType() {
    let a: int?[][] = [[null], [1]];
    let b: double?[][] = [[null], [1], [2.5]];
    let c: double?[][] = [[null, 1], [1], [2.5]];
    let d: int?[2][2] = [[null, 1], [null, null]];
    let e: int?[2][1] = [[1], [null]];
    let f: string?[string][] = [[], ["a": null], ["b": "x"]];
    let g: int?[][string] = ["x": [null], "y": [1]];
    let h: int?[][] = [[null; 2], [1]];
    let i: float?[][] = [[1], [null], [2.5]];
    let j: int?[]?[] = [null, [null], [1], []];
    println("${a} ${b} ${c}\n${d} ${e}\n${f} ${g}\n${h} ${i} ${j}");
}

method sansType() {
    println([[null], [1]]);
    println([[1], [null]]);
    println([[], [null], [1]]);
    println([null, [null], [1]]);
    println([[1.5], [null], [2]]);
    println([[1, null], [2.5]]);
    println([[[null]], [[1]], []]);
    println([[[1], []], [], [[null, 2]], [[2.5]]]);
    println(["x": [null], "y": [1]]);
    println([1: ["a": null], 2: [], 3: ["b": [true]]]);
    println([["a": 1], ["b": 2.5], ["c": null]]);
    println([["a": 1, "b": null], ["c": 2.5]]);
    println([[null, [1]], [[null]]]);
}

method partout(vrai: bool) {
    affiche([[null], [1]]);
    println(renvoie());
    println(Grille { cases: [[1], [null]] });
    println(Reponse.Lignes([[null], [1]]));

    let a = if (vrai) [null] else [1];
    let b: int?[][] = if (vrai) [[null]] else [[1], []];
    let c = match (vrai) { true => [1]; false => [null]; };
    println("${a} ${b} ${c}");
    // Un [] que le « if » a déjà changé en dictionnaire vide.
    println([if (vrai) [] else ["a": 1], ["b": null]]);
    println([if (vrai) ["a": null] else [], ["b": 1]]);

    var d: int?[][] = [];
    d = [[1], [null]];
    d.push([null]);
    println("${d} ${d == [[1], [null], [null]]} ${[[1], [2]] == [[null], [1]]}");
    println([1, 2].map(n => if (n > 1) [n] else [null]));

    let v: int?[] = [7];
    println([[null], v, [1]]);
    let x = float(0.5);
    let y = [[0.1], [x], [null]];       // 0.1 devient un float, comme x
    let z: float?[][] = y;
    println(z);
}

method objets() {
    let a: Animal?[][] = [[Chat { }], [null], [Chien { }]];
    let b: Animal[][] = [[Chat { }], [], [Chien { }, Chat { }]];
    let c: Animal?[][string] = ["x": [Chat { }], "y": [null, Chien { }]];
    println("${a} ${b} ${c}");
    println([[Chat { }], [null]]);
}

method fonctions() {
    let t: ((int) => int)?[][] = [[null], [x => x + 1, null], [x => x * 2]];
    println(t.map(l => l.map(f => if (f != null) f(10) else 0)));
}

method main() {
    avecType();
    sansType();
    partout(true);
    partout(false);
    objets();
    fonctions();
}
