// if (let x = valeur) : tester qu'une valeur n'est pas null, et la nommer d'un même geste.

class Compte {
    let nom: string;
    var limite: int? = null;
    var parent: Compte? = null;
    weak var ami: Compte? = null;
    destructor() { println("  au revoir ${nom}"); }
    method(string?) devise(n: int) { return if (n > 0) "devise ${n} de ${nom}" else null; }
}

struct Point { x: int; y: int; nom: string?; }
exception Rate { message: string; }

method(Compte?) trouve(nom: string) { return if (nom == "") null else Compte { nom: nom }; }
method(int?) moitie(n: int) { return if (n % 2 == 0) n / 2 else null; }
method(Compte?) risqueTout(n: int) { if (n > 2) { throw Rate { message: "tout : ${n}" }; } return trouve("sauvé ${n}"); }
method(string) seulRisque(n: int) { if (let c = risqueTout(n)) { return c.nom; } return "rien"; }     // l'erreur ne peut venir que du test
method(string) risque(n: int) { if (n > 2) { throw Rate { message: "trop : ${n}" }; } return "ok ${n}"; }

method champs() {
    println("champs");
    let c = Compte { nom: "Zoé" };
    if (let limite = c.limite) { println("  ${limite}"); } else { println("  sans limite"); }
    c.limite = 12;
    if (let limite = c.limite) {
        c.limite = null;                // le nom garde la valeur testée
        println("  ${limite + 1} ${c.limite == null}");
    } else { println("  jamais"); }
    c.parent = Compte { nom: "Max" };
    if (let p = c.parent) {
        c.parent = null;
        println("  ${p.nom} est encore là");
    }
    c.ami = c;
    if (let a = c.ami) { println("  ami ${a.nom}"); }
}

method enchaine() {
    println("enchaîne");
    if (let a = trouve("Ana") && a.nom.length > 5) { println("  long"); } else { println("  court ou absent"); }
    if (let a = trouve("Ana") && let b = trouve("Bob") && a.nom.length == b.nom.length) { println("  ${a.nom} et ${b.nom}"); }
    if (1 < 2 && let n = moitie(8) && let m = moitie(n) && m == 2) { println("  ${n} ${m}"); }
    if (let n = moitie(8) && let m = moitie(n + 1)) { println("  jamais ${m}"); }
    else if (let n = moitie(20)) { println("  sinon ${n}"); }
    else { println("  jamais"); }
}

method(string) premier(noms: string[]) {
    for (let nom in noms) {
        if (let c = trouve(nom) && c.nom != "x") { return "trouvé ${c.nom}"; }
        if (let c = trouve(nom)) { println("  passe ${c.nom}"); continue; } else { println("  vide"); }
    }
    return "rien";
}

method boucles() {
    println("boucles");
    var n = 64;
    while (let m = moitie(n)) { n = m; printf("  ${n}"); }
    println("");
    var reste = ["x", "c", "a", "b", "d"];
    while (let nom = (if (reste.length > 0) reste.pop() else null) && nom != "a") {
        if (nom == "b") { continue; }
        println("  ${nom}");
    }
    while (let nom = (if (reste.length > 0) reste.pop() else null)) { println("  reste ${nom}"); if (nom == "c") { break; } }
    var i = 0;
    while (i < 5 && let c = trouve("tour ${i}")) {
        i++;
        if (i == 1) { continue; }
        if (i == 3) { break; }
        println("  ${c.nom}");
    }
    // Chaque tour a son propre nom, que garde une fonction.
    let actions: (() => string)[] = [];
    var k = 22;
    while (let m = moitie(k)) { k = m - 1; actions.push(() => "garde ${m}"); }
    for (let a in actions) { println("  ${a()}"); }
}

method valeurs() {
    println("valeurs");
    let c = Compte { nom: "Léa", limite: 5 };
    println("  ${if (let l = c.limite) l * 2 else -1} ${if (let l = c.limite && l > 5) l * 2 else -1}");
    println("  " + (if (let p = c.parent) p.nom else if (let d = c.devise(3)) d.toUpper() else "rien"));
    let p = Point { x: 1, y: 2, nom: "origine" };
    println(if (let nom = p.nom && let t = trouve(nom)) "  ${t.nom}" else "  sans nom");
    let t: int?[] = [1, null, 3];
    var total = 0;
    for (let x in t) { if (let n = x) { total += n; } }
    println("  ${total}");
    let ages = ["Zoé": 12];
    if (let age = ages["Zoé"]) { println("  ${age}"); }
    if (let q = (if (total > 3) p else null)) { println("  ${q}"); }
}

method erreurs() {
    println("erreurs");
    for (let i in 1..4) {
        try {
            if (let c = trouve("essai ${i}") && risque(i) != "ok 2" && let d = c.devise(i)) { println("  ${d} ${risque(i + 1)}"); }
            else { println("  sinon"); }
        } catch (e: Rate) { println("  ${e.message}"); }
    }
    for (let n in 2..3) { try { println("  ${seulRisque(n)}"); } catch (e: Rate) { println("  ${e.message}"); } }
    let texte = (n: int) => if (let c = trouve("v${n}") && let d = c.devise(n - 1)) d + risque(n) else "non";
    try { println("  ${texte(1)} ${texte(2)}"); println(texte(3)); } catch (e: Rate) { println("  ${e.message}"); }
}

// Une valeur déjà rangée dans une variable « let ».
method rangee(c: Compte?) {
    let d = c?.parent;
    if (let a = c && let b = d) { println("  ${a.nom} ${b.nom}"); }
    let e = trouve("Léo");
    for (let i in 1..2) { if (let f = e) { println("  ${f.nom} ${i}"); } }
    println("  ${if (let f = e && let g = c) f.nom + g.nom else "personne"}");
    if (e != null) { println("  ${e.nom}"); }
}

method suivi(v: string?) {
    var w = v;
    if (let nom = w) { println("  ${nom.length} ${w.length}"); w = null; }     // `w` aussi est connue
    if (let nom = w) { println("  jamais"); }
    let nom = "dehors";
    if (let nom = v) { let nom = nom + "!"; println("  ${nom}"); }
    println("  ${nom}");
}

method main() {
    champs();
    enchaine();
    println("  ${premier(["", "x", "ok", "non"])} ${premier([])}");
    boucles();
    valeurs();
    erreurs();
    println("rangée");
    rangee(null);
    rangee(Compte { nom: "Zoé", parent: Compte { nom: "Max" } });
    println("suivi");
    suivi("abc");
    suivi(null);
}
