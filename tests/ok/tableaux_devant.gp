// Ajouter et retirer devant, derrière et au milieu : un tableau peut commencer plus loin dans sa place. Chaque opération est comparée à la
// même, faite avec des morceaux recopiés.
struct Fiche { nom: string; n: int; ok: bool; }
class Objet { let nom: string; var vivant: bool = true; }

method compare<T>(titre: string, fais: (int) => T, texte: (T) => string) {
    for (let graine in 1..12) {
        seedRandom(graine);
        var t: T[] = [];
        var modele: T[] = [];
        let devant = random(0..10);         // plus ou moins souvent d'un côté ou de l'autre
        let grandit = random(3..7);
        for (let k in 1..600) {
            let n = t.length;
            let choix = random(0..9);
            let place = if (random(0..9) < devant) 0 else if (random(0..1) == 0) random(0..n) else n;
            if (choix < grandit) {
                let x = fais(k);
                if (place == n && random(0..1) == 0) { t.push(x); } else { t.insert(place, x); }
                modele = modele.slice(0, place) + [x] + modele.slice(place);
            } else if (n > 0) {
                let i = min(place, n - 1);
                let x = t.removeAt(i);
                if (texte(x) != texte(modele[i])) { println("${titre} : ${texte(x)} au lieu de ${texte(modele[i])}"); return; }
                modele = modele.slice(0, i) + modele.slice(i + 1);
            }
            if (k % 100 == 0) {
                match (random(0..5)) {
                    0 => { t.reverse(); modele.reverse(); }
                    1 => { let autre = t.copy(); t.insertAll(n / 3, autre); modele = modele.slice(0, n / 3) + modele + modele.slice(n / 3); }
                    2 => { t.pushAll(t); modele = modele + modele; }
                    3 => { let ancien = t; t = ancien.copy(); ancien.clear(); ancien.push(fais(0)); }
                    4 => { while (t.length > 0) { t.removeAt(0); } modele = []; }
                    else => { if (t.length > 0) { t.pop(); modele.pop(); } }
                }
            }
            if (t.length != modele.length || t.map(texte).join(" ") != modele.map(texte).join(" ")) {
                println("${titre}, graine ${graine}, tour ${k} : différents");
                return;
            }
        }
    }
    println("${titre} : pareil");
}

method main() {
    compare<int>("int", k => k, x => "${x}");
    compare<bool>("bool", k => k % 3 == 0, x => "${x}");
    compare<char>("char", k => if (k % 2 == 0) 'é' else 'a', x => "${x}");
    compare<string>("string", k => "n${k}", x => x);
    compare<int?>("int?", k => if (k % 4 == 0) null else k, x => "${x ?? -1}");
    compare<Fiche>("struct", k => Fiche { nom: "f${k}", n: k, ok: k % 2 == 0 }, x => "${x}");
    compare<Objet>("class", k => Objet { nom: "o${k}" }, x => x.nom);
    compare<int[]>("int[]", k => [k, k + 1], x => "${x}");

    // Une file d'attente, dans les deux sens : cent mille passages, sans grandir ni ralentir.
    let file = [1, 2, 3];
    var s = 0;
    for (let i in 1..100_000) { file.push(i); s += file.removeAt(0); }
    for (let i in 1..100_000) { file.insert(0, i); s += file.pop(); }
    println("${s} ${file}");

    // Des deux côtés à la fois.
    let t: int[] = [];
    for (let i in 1..50_000) { t.insert(0, -i); t.push(i); }
    println("${t.length} ${t[0]} ${t[49_999]} ${t[50_000]} ${t.last()} ${t.sum()}");
    while (t.length > 2) { t.removeAt(0); t.pop(); }
    println(t);

    // Une boucle voit les changements, comme avant.
    let u = [1, 2, 3, 4, 5, 6];
    for (let x in u) { printf("${x} "); if (x % 2 == 1) { u.removeAt(0); } } //! Retirer un élément de « u » pendant qu'on le parcourt
    println(u);

    // Une copie pour une autre tâche part du premier élément, et ce qui reste devant ne la suit pas.
    let noms = ["a", "b", "c", "d"];
    noms.removeAt(0);
    println(start(() => { noms.insert(0, "z"); noms.removeAt(1); return noms; }).wait());
    println(noms);
}
