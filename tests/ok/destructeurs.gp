// Quand un objet disparaît, son destructeur se lance : une seule fois, aussitôt, et le dernier objet d'abord.
class Trace {
    let nom: string;
    destructor() { println("  fin de ${nom}"); }
}

interface Animal { method(string) nom(); }
class Chien implements Animal {
    private let n: string;
    var ami: Animal?;
    weak var maître: Animal?;
    constructor(n: string, ami: Animal?) { this.n = n; this.ami = ami; }
    method(string) nom() { return n; }
    private method(string) dit(a: Animal?) { return if (a == null) "personne" else a.nom(); }
    destructor() { println("  ${n} s'en va, ami : ${dit(ami)}, maître : ${dit(maître)}"); }
}

struct Paire { a: Trace; b: Trace; }
enum Boite { Vide, Pleine(a: Trace, b: Trace) }
class Seul { destructor() { println("  seul"); } }

class Maison {
    let porte: Trace;
    let toit: Trace = Trace { nom: "toit" };
    var pièces: Trace[] = [];
    destructor() {
        println("  maison, porte ${porte.nom}, ${pièces.length} pièces");
        let clé = Trace { nom: "clé" };
        pièces.pop();
        if (pièces.length > 0) { return; }
        println("  jamais");
    }
}

// « this » sert librement tant que dure le destructeur ; une référence faible, elle, ne voit déjà plus l'objet.
class Moi {
    let vus: int[];
    weak var moi: Moi?;
    method(bool) estMoi(m: Moi) { return m == this; }
    destructor() {
        let nombre = () => vus.length;
        let ici = [this, this];
        weak var encore: Moi? = this;
        println("  ${nombre()} ${ici.length} ${estMoi(this)} ${ici.all(m => m == this)} ${moi == null} ${encore == null}");
    }
}

// Un destructeur peut faire disparaître d'autres objets, et changer ceux qui restent.
class Compteur { var vivants: int = 0; var total: int = 0; }
class Jeton {
    let c: Compteur;
    constructor(c: Compteur) { this.c = c; c.vivants++; c.total++; }
    destructor() { c.vivants--; if (c.total < 5) { let autre = Jeton(c); } }
}
class Registre { var ouverts: Trace[string] = []; }
class Session {
    let r: Registre;
    let nom: string;
    destructor() { r.ouverts.remove(nom); println("  ${r.ouverts.length} restent"); }
}

class Coffre { let trésor: Trace; let sauvés: Trace[]; destructor() { sauvés.push(trésor); println("  coffre"); } }

method(Trace) t(nom: string) { return Trace { nom: nom }; }
method(Trace) crée() { let a = t("a"); let b = t("b"); return a; }
method garde(x: Trace) { println("garde ${x.nom}"); }
method(string) sortie(n: int) {
    let avant = t("avant ${n}");
    for (var i = 0; i < 4; i++) {
        let tour = t("tour ${i}");
        if (i == 0) { continue; }
        if (i == n) { return "renvoyé " + tour.nom; }
        if (i == 2) { break; }
    }
    return "fini";
}

method blocs() {
    println("blocs");
    { let x = t("x"); let y = t("y"); println("dedans"); }
    let r = crée();
    println("rendu ${r.nom}");
    garde(t("passager"));
    println(sortie(1));
    println(sortie(3));
    if (t("condition").nom == "condition") { println("dans le if"); }
    println(match (t("choix").nom) { "choix" => "oui"; else => "non"; });
    for (let e in [t("e1"), t("e2")]) { println("parcours ${e.nom}"); }
    var tours = 0;
    while (tours < 2) { let w = t("while ${tours}"); tours++; }
    println("fin des blocs");
}

method places() {
    println("places");
    var v = t("v1"); v = t("v2"); println("variable");
    var o: Trace? = t("o"); o = null; println("null");
    var p = Paire { a: t("pa"), b: t("pb") };
    p.a = t("pc"); println("champ");
    let q = p; println("copie");
    var f = [t("f1"), t("f2")]; f = [t("f3")]; println("tableau");
    let e = Boite.Pleine(t("e1"), t("e2")); println("enum");
    let même = v; println("même objet");
}

method collections() {
    println("collections");
    let tab = [t("t1"), t("t2"), t("t3"), t("t4")];
    tab.pop(); println("pop");
    tab.removeAt(0); println("removeAt");
    tab[0] = t("t5"); println("élément");
    tab.insert(0, t("t6")); println("insert");
    println([t("m1"), t("m2")].map(x => x.nom + "!").join(","));
    let g = [t("g1"), t("g2"), t("g3")].filter(x => x.nom != "g2"); println("filter ${g.length}");
    let u = [t("u1"), t("u2")].find(x => x.nom == "u2"); println("find ${u!.nom}");
    let d = ["k": t("d1"), "l": t("d2"), "m": t("d3")];
    d["k"] = t("d4"); println("dictionnaire");
    d.remove("l"); println("remove");
    var fixe: Trace[2] = [t("x1"), t("x2")];
    fixe[1] = t("x3"); println("taille fixe");
}

method captures() {
    println("captures");
    var f = () => "rien";
    { let c = t("capturé"); var n = t("partagé"); f = () => { n = t(c.nom + "+"); return n.nom; }; }
    println(f());
    println(f());
    f = () => "rien";
    println("oubliée");
    var g = () => "rien";
    { let c1 = t("c1"); let c2 = t("c2"); let c3 = t("c3"); g = () => c2.nom + c1.nom + c3.nom; }
    println(g());
}

method objets() {
    println("objets");
    { let a: Animal = Chien("Rex", Chien("Milou", null)); println(a.nom()); }
    {
        let ami = Chien("Ami", null);
        { let maître = Chien("Maître", ami); ami.maître = maître; }
        println("plus de maître");
    }
    { let s = Seul { }; }
    { let m = Maison { porte: t("porte") }; m.pièces.push(t("p1")); m.pièces.push(t("p2")); }
    { let m = Moi { vus: [5] }; m.moi = m; }
    let c = Compteur { };
    { let j = Jeton(c); }
    println("${c.vivants} vivants sur ${c.total}");
    let r = Registre { };
    r.ouverts = ["x": t("rx"), "y": t("ry")];
    { let s = Session { r: r, nom: "x" }; }
    let sauvés: Trace[] = [];
    { let c = Coffre { trésor: t("trésor"), sauvés: sauvés }; }
    println("${sauvés.length} sauvé : ${sauvés[0].nom}");
}

// De très longues chaînes : aucune ne doit épuiser la pile, ni oublier un destructeur. vus : destructeurs lancés, ce qu'ils
// ont fait, fautes.
class Témoin { let vus: int[]; destructor() { vus[1]++; } }
class Garde { let m: Maillon; let vus: int[]; destructor() { vus[1] += if (m.vus[0] == vus[0]) 1 else 0; } }
class Maillon {
    let n: int;
    let vus: int[];
    let mode: int;
    var suivant: Maillon?;
    destructor() {
        if (n != vus[0]) { vus[2]++; }
        vus[0]++;
        if (mode == 0) { // ce qui disparaît dans un destructeur disparaît aussitôt, même ici
            let avant = vus[1];
            { let t = Témoin { vus: vus }; }
            if (vus[1] != avant + 1) { vus[2]++; }
        }
        if (mode == 1) { { let moi = [this]; vus[1] += moi.length; } suivant = null; }
        if (mode == 2) { let moi = [this]; suivant = null; vus[1] += moi.length; }
        if (mode == 3) { suivant = null; { let moi = [[[[this]]], [[[this]]]]; vus[1] += moi.length; } }
        if (mode == 4) { let tout = [suivant, this]; suivant = null; vus[1] += tout.length; }
        if (mode == 5) { { let g = Garde { m: this, vus: vus }; } suivant = null; }
    }
}
class Grain { var suivant: Grain?; let t: Témoin?; }
class Arbre {
    let vus: int[];
    let grains: int = 0;
    var fils: Arbre[] = [];
    destructor() {
        let moi = [this];
        vus[0] += moi.length;
        if (grains == 0) { return; }
        let avant = vus[0];
        {
            var g = Grain { t: Témoin { vus: vus } };
            for (var i = 1; i < grains; i++) { g = Grain { suivant: g }; }
        }
        if (vus[0] != avant) { vus[2]++; } // les autres arbres attendent la fin de ce destructeur
    }
}
method(Arbre) pousse(vus: int[], hauteur: int) {
    let a = Arbre { vus: vus };
    for (var i = 0; i < 3 && hauteur > 0; i++) { a.fils.push(pousse(vus, hauteur - 1)); }
    return a;
}
method tronc(vus: int[], hauteur: int, branches: int, grains: int) {
    var a = Arbre { vus: vus, grains: grains };
    for (var i = 0; i < hauteur; i++) {
        let b = Arbre { vus: vus, grains: grains };
        b.fils.push(a);
        for (var k = 0; k < branches; k++) { b.fils.push(Arbre { vus: vus, grains: grains }); }
        a = b;
    }
}
method montre(nom: string, vus: int[]) { println("${nom} : ${vus[0]} ${vus[1]} ${vus[2]}"); }
method chaînes() {
    for (var mode = 0; mode < 6; mode++) {
        let vus = [0, 0, 0];
        {
            var tête: Maillon? = null;
            for (var i = 99999; i >= 0; i--) { tête = Maillon { n: i, vus: vus, mode: mode, suivant: tête }; }
        }
        montre("chaîne ${mode}", vus);
    }
    var vus = [0, 0, 0];
    { let a = pousse(vus, 8); }
    montre("arbre", vus);
    vus = [0, 0, 0];
    tronc(vus, 1000, 20, 0);
    montre("tronc", vus);
    vus = [0, 0, 0];
    tronc(vus, 400, 3, 600);
    montre("grains", vus);
}

method main() {
    blocs();
    places();
    collections();
    captures();
    objets();
    chaînes();
}
