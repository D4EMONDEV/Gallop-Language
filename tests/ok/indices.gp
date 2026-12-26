// for (let i, x in t) : l'indice, puis l'élément. Pour un dictionnaire : la clé, puis la valeur.
class Objet { let nom: string; destructor() { println("  fin de ${nom}"); } }
struct Point { x: int; nom: string; }

method main() {
    let noms = ["Zoé", "Luc", "Ana"];
    for (let i, nom in noms) { println("${i + 1}. ${nom}"); }
    for (let i, c in "aé日z") { printf("${i}${c} "); }          // en caractères, et non en octets
    for (let i, c in "") { println("jamais"); }
    println("");
    let fixe: string[3] = ["x", "y", "z"];
    for (let i, x in fixe) { printf("${i}${x} "); }
    for (let i, rang in [[1, 2], [3]]) { for (let j, x in rang) { printf("${i}${j}${x} "); } }
    println("");
    for (let cle, x in ["a": 1, "b": 2]) { printf("${cle}${x} "); }
    println("");

    let t = [1, 2, 3];
    for (let i, x in t) { if (i < 3) { t.push(x * 10); } }      // le corps peut modifier le tableau
    for (let i, x in t) { if (x == 2) { continue; } if (i == 4) { break; } printf("${i}:${x} "); }
    println("");
    let points = [Point { x: 1, nom: "p" + "1" }, Point { x: 2, nom: "p2" }];
    for (let i, p in points) { points[i].x = p.x * 5; printf("${p.x} "); }
    println("${points[0].x} ${points[1].x}");

    var objets = [Objet { nom: "A" }, Objet { nom: "B" }];
    let garde: (() => string)[] = [];
    for (let i, o in objets) {
        if (i == 0) { objets = []; println("  vidé"); }         // le tableau parcouru reste en vie
        garde.push(() => "${i}${o.nom}");
    }
    println(garde.map(f => f()).join(" "));
    garde.pop();
    println("fin");
    let peut: string?[] = ["u", null];
    for (let i, x in peut) { println("${i} ${x ?? "rien"}"); }
}
