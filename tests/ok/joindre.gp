// Réunir des tableaux : pushAll, insertAll, a + b et flatten ; setAll pour les dictionnaires.
interface Animal { method(string) cri(); }

class Chien implements Animal {
    let nom: string;
    method(string) cri() { return "${nom} : ouaf"; }
}

class Chat implements Animal {
    let nom: string;
    method(string) cri() { return "${nom} : miaou"; }
}

class Bavard {
    let nom: string;
    let table: Bavard[string]?;
    destructor() {
        println("${nom} s'en va");
        if (let d = table) {        // change le dictionnaire que setAll est en train de lire
            d["intrus ${nom}"] = Bavard { nom: "intrus", table: null };
            println("retiré : ${d.remove("b")}");
        }
    }
}

struct Point { x: int; nom: string = ""; }

class Sac {
    var t: int[] = [1];
    var d: int[string] = [];
    static var total: string[] = ["début"];
    method(int[]) grandit() { t.push(t.length + 1); return t; }
    method remplace() { t.pushAll(vide()); }
    private method(int[]) vide() { t = [0]; return [7, 8]; }
}

class Pile<T> {
    let elements: T[] = [];
    method empile(plus: T[]) { elements.pushAll(plus); }
    method(T[]) avec(plus: T[]) { return elements + plus; }
}

method(T[]) deuxFois<T>(t: T[]) { return t + t; }
method T[].ajoute<T>(autres: T[]) { pushAll(autres); }
method(int) somme(t: int[]) { return t.sum(); }
method(string) choix(t: int[]) { return "int[]"; }
method(string) choix(t: Animal[]) { return "Animal[]"; }

method ajouts() {
    println("-- pushAll");
    let a = ["pain", "lait"];
    let c = a;
    let b = ["sel"];
    a.pushAll(b);
    b.push("riz");
    println("${a} ${c} ${b}");
    a.pushAll([]);
    a.pushAll(a);
    println("${a} ${a.length}");
    let vide: string[] = [];
    vide.pushAll(vide);
    vide.pushAll(b);
    println(vide);
    let lignes = [[1, 2]];
    let ligne = [5];
    lignes.push([3, 4]);
    lignes.pushAll([ligne, [6]]);
    ligne.push(55);                 // le même tableau, pas une copie
    println(lignes);
    let fixe: int[3] = [7, 8, 9];
    let t = [1];
    t.pushAll(fixe);
    t.pushAll([0; 2]);
    println(t);
    let peut: int?[] = [null];
    peut.pushAll(t.slice(0, 2));
    peut.pushAll([3, null]);
    println(peut.map(n => n ?? -1));

    println("-- suites et textes");
    t.clear();
    t.pushAll(1..5);
    t.pushAll(0..<0 + t.length - 5);
    t.pushAll(10..1 by -4);
    t.pushAll(9223372036854775806..9223372036854775807);
    println(t);
    let lettres = ['x'];
    lettres.pushAll('a'..'e' by 2);
    lettres.pushAll("");
    lettres.pushAll("é🐎");
    lettres.insertAll(1, "où");
    println(lettres);
    lettres.clear();
    lettres.pushAll('\u{D7FE}'..'\u{E001}');    // ce qu'il y a entre les deux n'est pas un caractère
    println(lettres.map(l => int(l).toHex()));
    let moities = [0.5];
    moities.pushAll(1..3);
    println(moities);
    let rangs: int[] = [];
    rangs.pushAll(0..<3);
    rangs.insertAll(1, 10..<20 by 5);
    println(rangs);

    println("-- insertAll");
    for (let i in 0..3) {
        let m = [1, 2, 3];
        m.insertAll(i, [8, 9]);
        let s = [1, 2, 3];
        s.insertAll(i, s);
        println("${m} ${s}");
    }
    let n = [4];
    n.insertAll(0, 1..3);
    n.insertAll(2, []);
    println(n);
}

method reunions() {
    println("-- a + b");
    let matin = ["pain", "café"];
    let soir = ["soupe"];
    let jour = ["eau"] + matin + soir + [] + (matin + ["fin"]);
    println("${jour} ${matin} ${soir}");
    jour.clear();
    println("${matin + soir == ["pain", "café", "soupe"]} ${[1] + [2] == [1, 2]} ${[] + matin == matin}");
    let f: int[2] = [1, 2];
    println("${f + f} ${f + [3]} ${[0] + f} ${(f + f).length}");
    println("${[1, 2] + [0.5]} ${[0.5] + [1, 2]} ${[1] + [2] + [0.5]}");
    let entiers = [1, 2];
    println("${entiers + [0.5]} ${[0.5] + entiers} ${(entiers + entiers).sum()}");
    let decimaux: double[] = entiers + [3];
    let simples: float[] = [0.1] + [0.2];
    println("${decimaux} ${simples}");
    let peut: int?[] = entiers + [null];
    println(peut.length);
    println(somme([1, 2] + [3]));
    println("${choix([1] + [2])} ${choix([Chien { nom: "a" }] + [])}");
    var suite = [0];
    for (let i in 1..4) { suite = suite + [i * i]; }
    println(suite);
    println((if (suite.length > 3) suite + [100] else suite).length);
    for (let x in ["a"] + ["b"]) { printf("${x} "); }
    println("");

    println("-- des éléments d'un autre type");
    let chiens = [Chien { nom: "Rex" }, Chien { nom: "Pif" }];
    let animaux: Animal[] = [Chat { nom: "Mimi" }];
    animaux.pushAll(chiens);
    animaux.insertAll(0, chiens.slice(1));
    println((animaux + chiens.slice(0, 1)).map(a => a.cri()));
    println((chiens.slice(0, 1) + animaux).length);
    let copie: Animal[] = chiens + [];
    println(copie.length);

    println("-- flatten");
    println("${[[1, 2], [], [3]].flatten()} ${[["a"], ["b", "c"]].flatten()}");
    println([[[1], [2]], [[3]]].flatten());
    let grille: int[3][2] = [[1, 2], [3, 4], [5, 6]];
    println("${grille.flatten()} ${[f, f].flatten()}");
    println(chiens.map(c => [c.nom, c.cri()]).flatten());
    let rien: string[][] = [];
    println("${rien.flatten()} ${[rien, rien].flatten().length}");
    let points = [[Point { x: 1, nom: "un" }], [Point { x: 2 }, Point { x: 3, nom: "trois" }]].flatten();
    println(points + [Point { x: 4 }]);
}

method dictionnaires() {
    println("-- setAll");
    let ages = ["Zoé": 12, "Max": 9];
    let autres = ["Max": 10, "Lou": 3];
    ages.setAll(autres);
    ages.setAll(ages);
    ages.setAll([]);
    println("${ages} ${autres}");
    let carres: int[int] = [];
    for (let i in 1..100) { carres[i] = i * i; }
    for (let i in 1..99) { carres.remove(i); }
    let tous = [0: 0];
    tous.setAll(carres);
    println(tous);
    let noms: string[Point] = [Point { x: 1 }: "a"];
    noms.setAll([Point { x: 1 }: "b", Point { x: 2 }: "c"]);
    println(noms);
    for (let cle, _ in autres) { if (cle == "Max") { ages.setAll(["${cle} bis": 1]); } }
    println(ages);

    let gauche: Bavard[string] = [];
    let droite: Bavard[string] = [];
    gauche["a"] = Bavard { nom: "a1", table: droite };
    gauche["b"] = Bavard { nom: "b1", table: null };
    droite["a"] = Bavard { nom: "a2", table: null };
    droite["b"] = Bavard { nom: "b2", table: null };
    gauche.setAll(droite);
    println("${gauche.keys()} ${droite.keys()}");
    gauche.clear();
    droite.clear();
}

method partages() {
    println("-- dans des objets");
    let s = Sac { };
    s.t.pushAll(s.grandit());           // le tableau est lu après l'appel
    println(s.t);
    println(s.t.slice(0, 1) + s.grandit());
    s.remplace();                       // vide() change le champ, mais pas le tableau que l'on complète
    println(s.t);

}

method main() {
    ajouts();
    reunions();
    dictionnaires();
    partages();
    Sac.total.pushAll(["milieu"] + ["fin"]);
    println(Sac.total);
    let s = Sac { };
    s.d.setAll(["x": 1]);
    println(s.d);
    let p = Pile<string> { };
    p.empile(["a", "b"]);
    println("${p.avec(["c"])} ${p.elements} ${deuxFois([1, 2])}");
    let g = [1];
    g.ajoute([2, 3]);
    let ajoute = (x: int[]) => g.pushAll(x);
    ajoute([4]);
    println(g);
    let t = start(() => g + [5]);
    println("${t.wait()} ${g.length}");

    println("-- une partie qui change la précédente");
    var u = ["a${1}", "b${2}"];
    let change = () => { u = ["c${3}"]; return ["fin"]; };
    println(u + change());
    println(u + change() + u);
    u.pushAll(change());
    println(u);
}
