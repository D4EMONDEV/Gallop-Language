// Les grandes places de mémoire servent de nouveau : ce qu'elles contenaient avant ne doit jamais se voir.
class Bloc { let nombres: int[]; let notes: int?[]; }

method(int) remplit(taille: int, graine: int) {
    let t = [graine; taille];
    for (let i in 0..<t.length) { t[i] += i; }
    var s = 0;
    for (let x in t) { s = (s + x) % 1000003; }
    return s;
}
method(int) vides(taille: int) {        // une place neuve et une place reprise donnent les mêmes zéros
    let t = [0; taille]; let u: int?[] = [null; taille]; let v = [0.0; taille];
    var faux = 0;
    for (let i in 0..<taille) { if (t[i] != 0 || u[i] != null || v[i] != 0) { faux++; } }
    return faux;
}
method(int) pousse(combien: int) {
    let t: int[] = [];
    for (let i in 0..<combien) { t.push(i ^ 5); }
    var faux = 0;
    for (let i in 0..<combien) { if (t[i] != i ^ 5) { faux++; } }
    while (t.length > 1000) { t.pop(); }
    return faux + t.length;
}

method main() {
    for (let fois in 1..3) {
        println("${remplit(200000, 7)} ${remplit(700000, 9)} ${remplit(3000000, 1)} ${vides(200000)} ${vides(700000)}");
    }
    println("${pousse(1500000)} ${vides(1500000)} ${pousse(400000)}");
    let gardes: Bloc[] = [];
    for (let i in 1..12) {
        gardes.push(Bloc { nombres: [i; 300000], notes: [i; 150000] });
        if (i % 3 == 0) { gardes.removeAt(0); }
    }
    var s = 0;
    for (let b in gardes) { s += b.nombres.sum() + (b.notes[149999] ?? 0); if (b.nombres.any(x => x != b.nombres[0])) { println("faux"); } }
    println("${gardes.length} ${s}");
    let taches = [1, 2, 3, 4].map(k => start(() => remplit(400000 + k * 50000, k) + vides(500000)));
    println(taches.map(t => t.wait()));
    var texte = "";
    for (let i in 1..200000) { texte += "ligne ${i}\n"; }
    println("${texte.length} ${texte.split('\n').length} ${texte.toUpper().length} ${texte.replace("ligne", "l").length}");
}
