// Lancer, attraper, relancer ; et ce qu'un « finally » fait toujours.
exception SoldeInsuffisant { manque: int; }
exception CompteFerme { nom: string; raison: string? = null; }
exception Vide { }
exception Refus<T> { valeur: T; }
exception Bavarde {
    code: int;
    private secret: int = 42;
    method(string) toString() { return "code ${code}"; }
    method(bool) estGrave() { return code > secret; }
}
private exception Interne { cause: Vide; notes: string[] = []; }

class Compte {
    let nom: string;
    var solde: int = 0;
    var ferme: bool = false;
    method retirer(somme: int) {
        if (ferme) { throw CompteFerme { nom: nom, raison: "clos" }; }
        if (somme > solde) { throw SoldeInsuffisant { manque: somme - solde }; }
        solde -= somme;
    }
    destructor() { println("  (fin de ${nom})"); }
}

method(int) essai(c: Compte, somme: int) {
    let gardien = Compte { nom: "gardien ${somme}" };
    try {
        c.retirer(somme);
        return somme;
    } catch (e: SoldeInsuffisant) {
        println("manque ${e.manque}");
        return -e.manque;
    } catch (e) {
        println("autre : ${e}");
    } finally {
        println("finally ${gardien.nom}");
    }
    return 0;
}

method(int) boucle() {
    var n = 0;
    for (let i in 1..10) {
        try {
            if (i % 2 == 0) { continue; }
            if (i == 7) { break; }
            if (i == 5) { throw Vide { }; }
            n += i;
        } catch (e: Vide) {
            println("vide à ${i}");
        } finally {
            n += 100;
        }
    }
    return n;
}

method descendre(n: int) {
    if (n == 0) { throw Vide { }; }
    try { descendre(n - 1); } finally { printf("${n} "); }
}

// Un « return » attend la fin de tous les « finally » qui l'entourent, du plus proche au plus lointain.
method(string) imbriques() {
    var trace = "";
    try {
        try {
            try { return "valeur " + trace; } finally { trace += "a"; println(trace); }
        } finally { trace += "b"; println(trace); }
    } finally { trace += "c"; println(trace); }
}

// Une erreur lancée dans un « catch » ou un « finally » remplace la première.
method remplacer(dansFinally: bool) {
    try { throw Vide { }; }
    catch (e) { if (!dansFinally) { throw Bavarde { code: 1 }; } throw e; }
    finally { if (dansFinally) { throw Bavarde { code: 2 }; } }
}

method(T) refuser<T>(x: T) {
    throw Refus { valeur: x };
}
method(string) genre<T>(x: T) {
    try { refuser(x); } catch (e: Refus<int>) { return "entier ${e.valeur + 1}"; } catch (e: Refus<T>) { return "autre ${e.valeur}"; }
    return "rien";
}

method(string?) lire(texte: string?) {
    var t = texte;
    try {
        if (t == null) { throw Vide { }; }
        return t.toUpper();
    } catch (e: Vide) {
        t = "défaut";
    }
    return t;
}

class Fichier {
    let taille: int;
    static var ouverts: int = 0;
    constructor(taille: int) {
        Fichier.ouverts += 1;
        if (taille < 0) { throw Refus { valeur: "taille ${taille}" }; } // jamais terminé : son destructeur ne se lance pas
        this.taille = taille;
    }
    destructor() { println("  (fichier de ${taille} fermé)"); }
}

class Prudent {
    destructor() {
        try { throw Vide { }; } catch (e) { println("  (${e} dans un destructeur)"); }
    }
}
method(int) avecPrudent() {
    let p = Prudent { };
    throw Bavarde { code: 5 };
}

method main() {
    let c = Compte { nom: "Zoé", solde: 10 };
    println("${essai(c, 4)}, reste ${c.solde}");
    println("${essai(c, 40)}, reste ${c.solde}");
    c.ferme = true;
    println(essai(c, 1));
    println(boucle());
    try { descendre(4); } catch (e: Vide) { println("remonté"); }
    println(imbriques());
    for (let b in [false, true]) { try { remplacer(b); } catch (e) { println("remplacée : ${e}"); } }
    println("${genre(4)}, ${genre("a")}, ${genre([1.5])}");
    println("${lire("abc") ?? "?"} ${lire(null) ?? "?"}");
    for (let n in [3, -3]) {
        try { let f = Fichier(n); println(f.taille); } catch (e: Refus<string>) { println(e.valeur); }
    }
    println(Fichier.ouverts);
    try { println(avecPrudent()); } catch (e: Bavarde) { println("${e} ${e.estGrave()} ${e.code}"); }

    // Une erreur est une valeur comme une autre : on peut la garder, la comparer, ou la lancer plus tard.
    let prete = Interne { cause: Vide { }, notes: ["a", "b"] };
    println("${prete}, ${prete == Interne { cause: Vide { }, notes: ["a", "b"] }}");
    var gardee: Interne? = null;
    try { throw prete; } catch (e: Interne) { gardee = e; }
    println(gardee?.notes?.length ?? 0);
    var toutes: string[] = [];
    let actions: (() => void)[] = [() => { throw prete; }, () => { descendre(1); }, () => println("rien"), () => { throw Bavarde { code: 9 }; }];
    for (let i, action in actions) {
        try { action(); toutes.push("ok"); } catch (e) {
            let plusTard = () => "${i}:${e}";       // l'erreur attrapée reste utilisable
            toutes.push(plusTard());
        }
    }
    println(toutes.join(" | "));
    try { } finally { println("sans rien"); }
    try { println("ni erreur"); } catch (e: Vide) { println("jamais"); } catch (e) { println("non plus"); }
}
