// valeur ?? { ... } : dire pourquoi avant de s'en aller, ou calculer une autre valeur, donnée par « give ».
struct Tir { ligne: int; colonne: int; }
class Bateau { let nom: string; destructor() { println("coulé : ${nom}"); } }
exception Refus { message: string; }

method(string) joue(saisies: string[]) {
    var tirs = 0;
    for (let s in saisies) {
        let parts = s.split(' ');
        let ligne = parts[0].toInt() ?? {
            println("La ligne doit être un nombre : ${s}");
            continue;
        };
        let colonne = (if (parts.length > 1) parts[1].toInt() else null) ?? {
            if (s == "fin") { break; }
            println("La colonne doit être un nombre : ${s}");
            continue;
        };
        println(Tir { ligne: ligne, colonne: colonne });
        tirs++;
    }
    return "${tirs} tirs";
}
method(Bateau?) cherche(nom: string, port: Bateau[]) { return port.find(b => b.nom == nom); }

method(int) valeur(d: int[string], nom: string) {
    return d[nom] ?? {
        let taille = nom.length;
        for (let i in 1..3) { if (nom.contains("${i}")) { give i * 100; } }
        if (taille > 5) { give -1; }
        println("inconnu : ${nom}");
        d[nom] = taille;
        give taille;
    };
}
method(string) prudent(texte: string?) {
    var trace = "";
    for (let tour in 1..3) {
        try {
            let t = texte ?? {
                trace += "a";
                try { if (tour == 1) { continue; } if (tour == 2) { throw Refus { message: "deux" }; } return trace + "!"; }
                finally { trace += "f"; }
            };
            return "${t} ${trace}";
        } catch (e: Refus) { trace += e.message; }
        finally { trace += "."; }
    }
    return "jamais";
}
method(int) somme(a: string, b: string) {
    // Au milieu d'un calcul, ce qui était déjà prêt est relâché.
    return "${a}-${b}".length + ajoute([a + "x", b + "y"], a.toInt() ?? {
        let detail = "${a} n'est pas un nombre";
        println(detail);
        return -detail.length;
    });
}
method(int) ajoute(t: string[], n: int) { return t.length + n; }
class Partie {
    let joueur: string;
    let score: int;
    constructor(texte: string?) {
        joueur = texte ?? { give "personne"; };
        score = texte?.toInt() ?? { let n = joueur.length; give n * 2; };
    }
}
method main() {
    println(joue(["1 2", "a 3", "4", "5 b", "fin", "0 9"]));
    println(joue(["7 8", "0"]));
    let port = [Bateau { nom: "Rex" }, Bateau { nom: "Lou" }];
    for (let nom in ["Lou", "Max"]) {
        let b = cherche(nom, port) ?? { let neuf = Bateau { nom: nom + "2" }; println("neuf"); give neuf; };
        println(b.nom);
    }
    let d = ["un": 1];
    println("${valeur(d, "un")} ${valeur(d, "a2")} ${valeur(d, "trois")} ${valeur(d, "trois")} ${valeur(d, "longues")}");
    println("${prudent("ok")} ${prudent(null)}");
    println("${somme("12", "3")} ${somme("a", "3")}");
    let p = Partie(null);
    println("${p.joueur} ${p.score} ${Partie("12").score}");
    // Emboîtés, dans une fonction, dans un match, et après un autre « ?? ».
    let lis = (s: string) => {
        let n = s.toInt() ?? { let m = s.trim().toInt() ?? { println("rien dans « ${s} »"); return 0; }; give m + 1000; };
        return n;
    };
    println("${lis("5")} ${lis(" 6 ")} ${lis("x")}");
    let choix = match (port.length) {
        2 => { let n = "z".toInt() ?? { let q = match (p.score) { 16 => { give 3; } else => 4; }; give q * 2; }; give n + 1; }
        else => 0;
    };
    println(choix);
    let court: (string) => int = s => s.toInt() ?? { give s.length; };
    println("${court("41")} ${court("abc")}");
    let double1: double = "x".toInt() ?? { give 2; };
    println(double1);
    var nom: string? = null;
    let sur = nom ?? { nom = "vu"; give "vide"; };
    println("${sur} ${nom ?? "null"}");
    let total = "3".toInt() ?? "4".toInt() ?? { println("non"); return; };
    println(total);
    let vide: string? = null;
    vide ?? { println("fini"); return; };
    println("jamais");
}
