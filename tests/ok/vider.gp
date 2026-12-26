// clear() sur les tableaux et les dictionnaires.
class Note {
    let nom: string;
    let ou: Note[];
    destructor() { printf("-${nom}(${ou.length}) "); }
}

class Carnet {
    var pages: string[int] = [];
    destructor() { printf("carnet ${pages.length} "); }
}

struct Point { x: int; nom: string; }
struct Case { a: int; b: int; c: int; d: int; }

method(int[]) mesNombres(n: int[]) { printf("une fois "); return n; }

method main() {
    let nombres = [3, 1, 2];
    let autre = nombres;            // le même tableau
    nombres.clear();
    println("${nombres} ${autre.length} ${autre.sum()} ${autre.max() ?? -1}");
    nombres.clear();
    nombres.push(7);
    mesNombres(nombres).clear();
    println("${autre.length}");
    for (let i in 1..1000) { nombres.push(i); }
    nombres.clear();
    nombres.push(4);
    println(nombres);

    // Chaque objet est libéré, et trouve le tableau déjà vide.
    let notes: Note[] = [];
    for (let nom in ["do", "ré", "mi"]) { notes.push(Note { nom: nom, ou: notes }); }
    let garde = notes[1];
    notes.clear();
    println("| ${garde.nom} ${notes.length}");

    // Pendant un parcours.
    let mots = ["un" + "", "deux" + "", "trois" + ""];
    for (let m in mots) { printf("${m} "); if (m == "deux") { mots.clear(); } }
    println(mots.length);

    let ages = ["Zoé" + "": [12], "Max" + "": [9, 10]];
    let memes = ages;
    for (let nom, a in ages) { printf("${nom} ${a} "); ages.clear(); }
    println("${memes.length} ${ages.contains("Zoé")} ${ages["Max"]?.length ?? -1} ${ages.keys()}");
    ages["Léa" + ""] = [8];
    ages.clear();
    ages.clear();
    for (let i in 1..100) { ages["n${i}"] = [i]; }
    println("${ages.length} ${ages["n57"]!}");
    // Vidé puis rempli pendant son propre parcours, qui s'arrête là.
    var vus = 0;
    for (let nom in ages) { vus++; ages.clear(); for (let i in 1..20) { ages["${nom} ${i}"] = [i]; ages.remove("${nom} ${i - 1}"); } if (vus > 50) { break; } }
    println("${vus < 50} ${ages}");

    let points = [Point { x: 1, nom: "a" + "b" }: "un" + "e"];
    points.clear();
    points[Point { x: 2, nom: "c" }] = "deux";
    println(points);
    let cases = [Case { a: 0, b: 0, c: 0, d: 0 }: 0];
    cases.clear();
    for (let i in 1..20) { cases[Case { a: i, b: 2 * i, c: 3 * i, d: 4 * i }] = i; }
    println("${cases.length} ${cases[Case { a: 7, b: 14, c: 21, d: 28 }] ?? -1} ${cases.values().sum()} ${cases.keys()[19]}");

    let c = Carnet { };
    for (let i in 1..3) { c.pages[i] = "page ${i}"; }
    c.pages.clear();
    let videe = c.pages.length == 0;
    println(videe);
}
