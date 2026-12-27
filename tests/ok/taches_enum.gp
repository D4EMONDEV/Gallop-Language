// Un enum dont un cas est bien plus grand que les autres : chaque cas n'occupe que sa place, et sa copie pour une autre tâche aussi.
enum Plan {
    Rien,
    Nom(nom: string),
    Points(t: int[]),
    Grille(a: int[16384], b: int[16384], c: int[16384], d: int[16384]),
}

class Carte {
    var plan: Plan;
    let titre: string;
}

method(string) decris(p: Plan) {
    return match (p) {
        Rien => "rien";
        Nom(n) => "le nom ${n}";
        Points(t) => "${t.length} points, ${t.sum()}";
        Grille(a, b, c, d) => "une grille, ${a[0]} et ${d[16383]}";
    };
}

method main() {
    let plans = [Plan.Rien, Plan.Nom("Zoé"), Plan.Points([1, 2, 3])];
    for (let i in 1..3) { plans.push(Plan.Nom("n° ${i}")); }
    println(start(() => plans.map(decris).join(" | ")).wait());

    // Le retour aussi est une copie.
    println(decris(start(() => Plan.Points([40, 2])).wait()));

    var g: int[16384] = [0; 16384];
    g[0] = 7;
    g[16383] = 9;
    let carte = Carte { plan: Plan.Grille(g, g, g, g), titre: "grande" };
    println(start(() => "${carte.titre} : ${decris(carte.plan)}").wait());
    carte.plan = Plan.Nom("petite");
    println(start(() => "${carte.titre} : ${decris(carte.plan)}").wait());

    // Beaucoup de petits, d'un bout à l'autre de la mémoire du programme.
    let noms: Plan[] = [];
    for (let i in 0..<20000) { noms.push(if (i % 2 == 0) Plan.Nom("${i}") else Plan.Points([i])); }
    let taches = [0, 1, 2, 3].map(n => start(() => noms.filter(p => p is Points(t) && t[0] % 4 == n).length));
    println(taches.map(t => t.wait()));
}
