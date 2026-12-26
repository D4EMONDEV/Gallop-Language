// Un « toString » peut changer ce que l'on est en train d'afficher : chaque élément reste en vie le temps d'être affiché.
class Monde { var liste: Vil[] = []; var dico: Vil[string] = []; var textes: string[] = []; var formes: Boite[] = []; var paire: Paire? = null; }
class Vil {
    let nom: string; weak var monde: Monde?;
    method(string) toString() {
        let m = monde;
        if (m != null) { m.liste = []; m.dico.remove(nom); m.textes = []; if (m.formes.length > 0) { m.formes.pop(); } m.paire = null; m.dico["neuf" + nom] = Vil { nom: "n" + nom }; }
        return "<" + nom + ">";
    }
    destructor() { println("~" + nom); }
}
enum Boite { Rien, Une(v: Vil, t: string), Deux(a: Boite, b: Boite) }
struct Paire { a: Vil; t: string[]; b: Vil; }
// Se retire du tableau dès qu'elle est affichée : ce qui la suit dans le même élément doit pourtant l'être encore.
class Fuite {
    let nom: string; weak var liste: Bulle?;
    method(string) toString() { println("vu " + nom); liste?.t?.pop(); return nom; }
    destructor() { println("~" + nom); }
}
class Bulle { let t: Duo[] = []; }
enum Duo { Rien, De(a: Fuite, b: Fuite) }
method fuite() {
    let b = Bulle { };
    b.t.push(Duo.De(Fuite { nom: "a" + "1", liste: b }, Fuite { nom: "b" + "1" }));
    println(b.t);
    println(b.t.length);
}
class Soi { let t: Soi[] = []; method(string) toString() { return "soi ${t}"; } }
method monde(n: int) {
    let m = Monde { };
    let v = (s: string) => { return Vil { nom: s + "x", monde: m }; };
    if (n == 0) { m.liste.push(v("a")); m.liste.push(v("b")); println(m.liste); println(m.liste.length); }
    if (n == 1) { for (let i in 1..9) { m.dico["d${i}x"] = v("d${i}"); } println("${m.dico} ${m.dico.length}"); }
    if (n == 2) { m.textes.push("t" + "u"); println("${m.textes} ${v("c")} ${m.textes}"); }
    if (n == 3) { m.formes.push(Boite.Une(v("e"), "e" + "f")); m.formes.push(Boite.Deux(Boite.Une(v("g"), "g" + "h"), Boite.Rien)); println(m.formes); }
    if (n == 4) { m.paire = Paire { a: v("i"), t: ["j" + "k"], b: v("l") }; let p = m.paire; if (p != null) { println(m.paire!); println(m.paire == null); } }
    if (n == 5) { m.formes.push(Boite.Une(v("e"), "e" + "f")); println("${m.formes[0]} ${m.formes.length}"); }
}
method main() {
    for (let i in 0..5) { println("--- ${i}"); monde(i); }
    fuite();
    let s = Soi { }; s.t.push(s); println(s); println(s.t); s.t.pop();
}
