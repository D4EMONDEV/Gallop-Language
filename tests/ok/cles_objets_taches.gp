// Une copie d'objet, dans une tâche, est une autre clé ; mais chaque copie se retrouve dans son dictionnaire.
class Joueur { let nom: string; }
struct Duo { a: Joueur; n: int; }
method(int) somme(tous: Joueur[], points: int[Joueur], duos: int[Duo]) {
    var s = 0;
    for (let j in tous) { s += points[j] ?? -1000; s += duos[Duo { a: j, n: 2 }] ?? -5000; }
    points[tous[0]] = 100; points.remove(tous[1]);
    return s + points.length + (points[tous[0]] ?? 0);
}
method main() {
    let tous = ["a", "b", "c", "d", "e", "f", "g", "h", "i", "j"].map(n => Joueur { nom: n });
    let points: int[Joueur] = []; let duos: int[Duo] = [];
    for (let i, j in tous) { points[j] = i; duos[Duo { a: j, n: 2 }] = 10 * i; }
    points.remove(tous[4]); points[tous[4]] = 4;
    let t = start(() => somme(tous, points, duos));
    println(t.wait());
    println(points.length);
    let rendu = start(() => { points[tous[0]] = 7; return points; }).wait();
    println("${rendu.length} ${rendu[tous[0]] ?? -1} ${rendu[rendu.keys()[0]] ?? -1} ${rendu.keys().map(j => rendu[j] ?? -1)}");
    println([1, 2, 3].parallelMap(x => x + (points[tous[x]] ?? 0)));
}
