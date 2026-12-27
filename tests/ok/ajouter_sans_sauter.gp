// Des additions qui dépendent d'un test, dans une boucle : le compilateur les écrit sans saut. Chaque compte est refait par filter.
struct Compte { nom: string; attendu: int; trouve: int; }

method main() {
    seedRandom(7);
    let t = (1..500).map(_ => random(-50..50));
    let mots = "Le vieux cheval gris galope encore, dit-on, au bord de l'eau. ";
    var a = 0; var b = 0; var c = 0; var d = 0; var e = 0; var f = 0; var g = 0; var h = 0; var i = 0; var j = 0; var k = 0; var l = 0;
    var dernier = 0; var m = 0; var o = 0;
    for (let x in t) {
        if (x > 10) { a++; }
        if (x <= 10) { b += 2; }
        if (x < 0) { c += 8; }
        if (x >= 0) { d--; }
        if (x > -20 && x < 20) { e++; }
        if (x < -20 || x > 20) { f += 4; }
        if (x % 2 == 0) { g += x; }
        if (x > 0) { h += x; }
        if (x < -5 || x == 3) { i += x; }
        if (!(x > 3 && x <= 30)) { j++; }
        if (x > 40) { k += 3; } else { k++; }
        if (x > 0) { dernier = 5; l++; }
        if (x > 0) { if (x < 9) { m++; } }
        if (x > dernier) { o += 1; }
    }
    let nombre = (condition: (int) => bool) => t.filter(condition).length;
    let somme = (condition: (int) => bool) => t.filter(condition).sum();
    let comptes = [
        Compte { nom: "a", attendu: nombre(x => x > 10), trouve: a },
        Compte { nom: "b", attendu: 2 * nombre(x => x <= 10), trouve: b },
        Compte { nom: "c", attendu: 8 * nombre(x => x < 0), trouve: c },
        Compte { nom: "d", attendu: -nombre(x => x >= 0), trouve: d },
        Compte { nom: "e", attendu: nombre(x => x > -20 && x < 20), trouve: e },
        Compte { nom: "f", attendu: 4 * nombre(x => x < -20 || x > 20), trouve: f },
        Compte { nom: "g", attendu: somme(x => x % 2 == 0), trouve: g },
        Compte { nom: "h", attendu: somme(x => x > 0), trouve: h },
        Compte { nom: "i", attendu: somme(x => x < -5 || x == 3), trouve: i },
        Compte { nom: "j", attendu: nombre(x => !(x > 3 && x <= 30)), trouve: j },
        Compte { nom: "k", attendu: 3 * nombre(x => x > 40) + nombre(x => x <= 40), trouve: k },
        Compte { nom: "l", attendu: nombre(x => x > 0), trouve: l },
        Compte { nom: "m", attendu: nombre(x => x > 0 && x < 9), trouve: m },
    ];
    for (let q in comptes) { if (q.attendu != q.trouve) { println("${q.nom} : ${q.trouve} au lieu de ${q.attendu}"); } }
    println("${a} ${b} ${c} ${d} ${e} ${f} ${g} ${h} ${i} ${j} ${k} ${l} ${m} ${o} ${dernier}");

    var voyelles = 0; var lettres = 0; var espaces = 0;
    for (let s in mots) {
        if (s == 'a' || s == 'e') { voyelles++; }
        if (s >= 'a' && s <= 'z') { lettres++; }
        if (s == ' ') { espaces++; }
    }
    println("${voyelles} ${lettres} ${espaces}");
    // Un total à virgule, un indice qui saute, et une boucle dans une autre.
    var total = 0.0; var place = 0; var croix = 0;
    for (let x in t) { if (x > 25) { total += 0.5; } }
    while (place < t.length) { if (t[place] > 0) { place += 2; } place++; }
    for (let y in 0..30) { for (let x in 0..30) { if (x + y == 30 || x == y) { croix++; } if (x > y) { croix += 2; } } }
    println("${total} ${place} ${croix}");
}
