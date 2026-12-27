// « s = s + x » ajoute à la fin du texte, comme « s += x » : le résultat est toujours celui que l'on aurait en recopiant tout.
class Page { var texte: string = ""; var titres: string[] = ["a", "b"]; static var journal: string = ""; }
class Bavard { let p: Page; method(string) toString() { p.texte = "changé"; return "bavard"; } }
struct Note { mot: string; n: int; }

method(string) ajoute(p: Page) { p.texte = p.texte + "[lu]"; return "x"; }

method main() {
    // Un long texte, fait de six façons.
    var a = ""; var b = ""; var c = ""; var d = ""; let p = Page { }; let mots: string[string] = [];
    mots["get"] = "";
    for (let i in 1..60_000) {
        a = a + "é";
        b = "${b}${i % 10}";
        c = "${c}${i % 10}" + ',' + "${i % 2 == 0}";
        p.texte = p.texte + "x";
        p.titres[1] = p.titres[1] + 'y';
        Page.journal = "${Page.journal}-";
        mots["sûr"] = (mots["sûr"] ?? "début ") + "a";
        mots["get"] = mots.get("get", "jamais") + 'é';
        mots["!"] = if (i == 1) "1" else mots["!"]! + "2";
        if (i > 1) { mots["!"] = mots["!"]! + "3"; }
    }
    println("${a.length} ${a[59_999]} ${b.length} ${b.substring(59_990)} ${c.length} ${c.substring(c.length - 14)}");
    println("${p.texte.length} ${p.titres[0]} ${p.titres[1].length} ${Page.journal.length}");
    println(mots.keys().map(k => "${k} ${mots[k]!.length} ${mots[k]!.substring(0, 7)}").join(", "));

    // Un autre nom du même texte garde l'ancien.
    var s = "un"; let avant = s; let garde = [s];
    s = s + " deux"; s = "${s} trois"; s = s + s; s = s + s.substring(0, 2) + "${s.length}";
    println("${avant} ${garde} ${s}");
    let n = Note { mot: s, n: 1 };
    s = s + "!";
    println("${n.mot.length} ${s.length}");

    // Ce qui suit peut changer le texte : il a été lu avant.
    p.texte = "p";
    p.texte = p.texte + ajoute(p);
    println(p.texte);
    p.texte = "p";
    p.texte = "${p.texte}${Bavard { p: p }}";
    println(p.texte);
    var t = "t";
    let change = () => { t = t + "+"; return "z"; };
    t = t + change();
    println(t);
    t = t + change() + change();
    println(t);
    var u = "u";
    u = u + match (u.length) { 1 => { u = "autre"; give "v"; } else => "w"; };
    println(u);

    // Un parcours garde le texte de départ.
    var w = "abc";
    for (let x in w) { w = w + x + x; }
    println(w);
    let d2: string[string] = ["k": "v"];
    let vieux = d2["k"]!;
    d2["k"] = d2["k"]! + d2["k"]! + "${d2.length}";
    println("${vieux} ${d2}");
    d = d + d; println("« ${d} »");

    // Une erreur en chemin ne change rien.
    try { s = s + rate(); } catch (e: Oups) { println("${s.length}"); }
}
exception Oups { }
method(string) rate() { throw Oups { }; }
