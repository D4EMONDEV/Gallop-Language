// Des objets tenus pendant une boucle, dont les références ne sont pas toujours comptées : voir compiler/m_counts.gp. Chacun doit disparaître au
// même moment que si elles l'étaient.
class Bete {
    let nom: string; var force: int; var suivant: Bete? = null;
    destructor() { println("  ${nom} s'en va"); }
}

method(Bete[]) troupe(n: int) { return (0..<n).map(i => Bete { nom: "b${i}", force: i * 7 % 5 }); }

method nourris(t: Bete[]) { for (let b in t) { b.force += 2; } }
method(int) total(t: Bete?[]) { var s = 0; for (let b in t) { if (b != null) { s += b.force; } } return s; }

method(string) plusFort(t: Bete[]) {
    var fort = t[0];
    for (let b in t) { if (b.force > fort.force) { fort = b; } }
    return fort.nom;
}

method(int) chaine(debut: Bete) {
    var b: Bete? = debut; var s = 0;
    while (b != null) { s = s * 10 + b.force; b = b.suivant; }
    return s;
}

// Le tableau se vide pendant qu'on le parcourt : `b` est le dernier à tenir sa bête.
method videEnRoute(t: Bete[]) { for (let b in t) { t.clear(); println("  encore là : ${b.nom}"); } }

// Celle que l'on regarde est remplacée.
method remplace(t: Bete[]) {
    for (let i in 0..<t.length) {
        let b = t[i];
        if (b.force > 2) { t[i] = Bete { nom: "neuve ${i}", force: 0 }; println("  remplacée : ${b.nom}"); }
    }
}

// La plus forte n'est plus tenue que par `fort`, puis plus du tout.
method gardeLaDerniere(t: Bete[]) {
    var fort = t[0];
    while (t.length > 0) { let b = t.pop(); if (b.force >= fort.force) { fort = b; } }
    println("  gardée : ${fort.nom}");
    fort = Bete { nom: "autre", force: 1 };
    println("  puis ${fort.nom}");
}

// La chaîne se défait derrière soi.
method defais(debut: Bete) {
    var b: Bete? = debut.suivant;
    debut.suivant = null;
    while (b != null) { let s = b.suivant; b.suivant = null; println("  quitte ${b.nom}"); b = s; }
}

method main() {
    let t = troupe(5);
    nourris(t); nourris(t);
    println("${total([t[0], null, t[3]])} ${plusFort(t)}");
    for (let i in 0..3) { t[i].suivant = t[i + 1]; }
    println("${chaine(t[0])} ${chaine(t[3])}");
    for (let b in t) { b.suivant = null; }
    println("vider"); videEnRoute(troupe(3));
    println("remplacer"); remplace(troupe(5));
    println("garder"); gardeLaDerniere(troupe(4));
    println("défaire");
    let u = troupe(4);
    for (let i in 0..2) { u[i].suivant = u[i + 1]; }
    let debut = u[0]; u.clear();
    defais(debut);
    println("fin");
}
