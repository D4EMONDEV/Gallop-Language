// De très nombreux petits objets, rendus et repris sans cesse : chacun garde ce qu'il contient, et tout est rendu à la fin.
class A { let a: int; }
class B { let a: int; let b: string; var suivant: B? = null; }
class C { let a: int; let b: string; let t: int[]; let d: int[string]; let e: double; let f: int[10]; }
class Fin { let nom: string; destructor() { perdus++; } static var perdus: int = 0; }
class Noeud { weak var parent: Noeud? = null; let enfants: Noeud[] = []; let nom: string; }

method(int) chaine(n: int) {
    var tete: B? = null;
    for (let i in 0..<n) { let b = B { a: i, b: "n${i}" }; b.suivant = tete; tete = b; }
    var total = 0;
    var b = tete;
    while (b != null) { total += b.a + b.b.length; b = b.suivant; }
    return total;
}

method main() {
    seedRandom(3);
    // Des durées de vie mélangées : une place rendue est reprise par un objet d'une autre taille voisine.
    let a: A?[] = [];
    let c: C?[] = [];
    let textes: string[] = [];
    for (let i in 0..<300) { a.push(null); c.push(null); textes.push(""); }
    var faux = 0;
    for (let tour in 1..60000) {
        let i = random(0..299);
        match (random(0..3)) {
            0 => { a[i] = A { a: i }; }
            1 => { c[i] = C { a: i, b: "c${i}", t: [i, i + 1], d: ["x": i], e: i / 2.0, f: [i; 10] }; }
            2 => { textes[i] = "${i}:" + textes[(i + 1) % 300]; if (textes[i].length > 400) { textes[i] = "${i}:"; } }
            else => { a[i] = null; c[(i + 7) % 300] = null; }
        }
        let j = random(0..299);
        if (let x = a[j]) { if (x.a != j) { faux++; } }
        if (let x = c[j]) { if (x.a != j || x.b != "c${j}" || x.t != [j, j + 1] || (x.d["x"] ?? -1) != j || x.f[9] != j) { faux++; } }
        if (textes[j] != "" && !textes[j].startsWith("${j}:")) { faux++; }
    }
    println("faux : ${faux}");
    println(chaine(50000));

    // Un texte qui grandit caractère par caractère, et passe par toutes les tailles de place.
    var s = "";
    for (let i in 0..<2000) {
        let avant = s;              // partagé : il ne doit pas changer
        s += char(97 + i % 26);
        if (avant.length != i || s.length != i + 1 || s[i] != char(97 + i % 26)) { println("texte faux à ${i}"); }
    }
    var u = "";
    for (let i in 0..<700) { u += if (i % 3 == 0) "é" else "ab"; }
    println("${s.length} ${s.substring(1990, 2000)} ${u.length} ${u.substring(695, 700)}");

    // Des tableaux de chaque petite taille, agrandis puis vidés.
    var total = 0;
    for (let n in 0..70) {
        let t: int[] = [];
        let o: string[] = [];
        for (let i in 0..<n) { t.push(i * n); o.push("${i}"); }
        while (t.length > n / 2) { t.pop(); }
        for (let i in 0..<n) { t.push(-i); }
        total += t.sum() + o.join("").length;
        o.clear();
        o.push("fin");
    }
    println(total);

    // Références faibles : l'objet disparaît, sa place reste réservée tant qu'une référence la regarde.
    let gardes: Noeud[] = [];
    for (let i in 0..<100) {
        let p = Noeud { nom: "p${i}" };
        for (let j in 0..<10) { let e = Noeud { nom: "e${i}-${j}", parent: p }; p.enfants.push(e); if (j == 5) { gardes.push(e); } }
        if (i % 2 == 0) { gardes.push(p); }
    }
    for (let i in 0..<500) { let autre = Noeud { nom: "autre ${i}" }; }
    println("${gardes.filter(g => g.parent != null).length} parents encore là, ${gardes.length} gardés");
    println(gardes.filter(g => g.parent != null).all(g => g.nom.startsWith("e" + g.parent!.nom.substring(1, g.parent!.nom.length))));

    // Une place rendue ressert : sans cela, ces objets prendraient plus d'un gigaoctet.
    var somme = 0;
    for (let i in 0..<8000000) {
        let n = Noeud { nom: "" };
        let e = Noeud { nom: "", parent: n };
        somme += if (e.parent == n) 1 else 0;
    }
    let pages = (readFile("/proc/self/statm") ?? "0 0").split(' ')[1].toInt() ?? 0;     // de 4096 octets
    println("${somme} ${if (pages < 150000) "sans grandir" else "${pages * 4096 / 1000000} Mo"}");

    // Les destructeurs passent toujours, une seule fois.
    {
        let f: Fin[] = [];
        for (let i in 0..<1000) { f.push(Fin { nom: "f${i}" }); }
        f.shuffle();
        while (f.length > 500) { f.removeAt(random(0..<f.length)); }
        println(Fin.perdus);
    }
    println(Fin.perdus);
}
