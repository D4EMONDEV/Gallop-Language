// S'en aller quand une valeur est null : « ?? return », « ?? throw », « ?? continue » et « ?? break ».
exception Rate { nom: string; }
class Objet { let nom: string; destructor() { println("  fin ${nom}"); } }
struct Paire { a: string; b: int?; }
method(Objet?) cree(nom: string) { return if (nom == "") null else Objet { nom: nom }; }
method(int?) nombre(s: string) { let n = s.toInt() ?? return null; return n + 1; }
method(double) reel(s: string) { let x: double = s.toInt() ?? return -1; return x / 2; }
method(string) deux(a: Objet, b: Objet) { return "${a.nom}+${b.nom}"; }
method(string) reunit(a: string, b: string) { return deux(cree(a) ?? return "sans a", cree(b) ?? return "sans b, ${a}"); }
method(Objet) rend(a: string, autre: Objet) { let o = cree(a) ?? return autre; return Objet { nom: o.nom + "!" }; }
method(Paire?) paire(s: string?) { let t = s ?? return null; return Paire { a: t, b: t.toInt() }; }
method(Paire) garde(s: string?) { return paire(s) ?? throw Rate { nom: s ?? "rien" }; }
method montre(s: string?) { s ?? return; println("long : ${s.length}"); }
method annonce(a: string, b: string) { println(deux(cree(a) ?? return, cree(b) ?? return)); println("annoncé"); }
method(int) essaie(noms: string[]) {
    var total = 0;
    for (let nom in noms) {
        try {
            let o = cree(nom) ?? continue;
            let n = o.nom.toInt() ?? break;
            total += n;
        } finally { println("  finally ${nom}"); }
    }
    return total;
}
method(string) dansTry(s: string?) {
    try { return s ?? throw Rate { nom: "vide" }; }
    catch (e: Rate) { return "attrapé ${e.nom}"; }
    finally { println("  toujours"); }
}
method(string) retourTry(s: string?) {
    let a = Objet { nom: "a" };
    try { let t = s ?? return "rien, ${a.nom}"; return t; } finally { println("  avant de partir"); }
}
method main() {
    println("${nombre("4") ?? -1} ${nombre("x") ?? -1} ${reel("5")} ${reel("")}");
    println(reunit("un", "deux")); println(reunit("", "deux")); println(reunit("un", ""));
    println(rend("z", Objet { nom: "autre" }).nom); println(rend("", Objet { nom: "autre" }).nom);
    println(paire("12") ?? Paire { a: "", b: null }); println(garde("7"));
    try { garde(null); } catch (e: Rate) { println(e); }
    montre("abc"); montre(null);
    annonce("un", "deux"); annonce("trois", ""); annonce("", "quatre");
    println(essaie(["1", "", "2", "x", "3"]));
    println(dansTry("oui")); println(dansTry(null)); println(retourTry("t")); println(retourTry(null));
    let fois2 = (s: string) => { let n = s.toInt() ?? return "?"; return "${n * 2}"; };
    println("${fois2("4")} ${fois2("q")}");
    println(["1", "2"].map(s => s.toInt() ?? throw Rate { nom: s }));
    try { println(["1", "z"].map(s => s.toInt() ?? throw Rate { nom: s })); } catch (e: Rate) { println(e); }
}
