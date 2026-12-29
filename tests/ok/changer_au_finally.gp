// Une valeur déjà lue reste celle d'avant, même si c'est le « finally » du bloc d'un cas qui change ensuite la variable.
class Objet {
    let nom: string;
    constructor(nom: string) { this.nom = nom; }
    destructor() { println("fin de ${nom}"); }
}
struct Point { x: int; nom: string; }

method(string) texte(n: int) { return "t${n}"; }
method(int) compte(l: string[]) { println("compte ${l}"); return l.length; }

method main() {
    var s = texte(1);
    var n = 1;
    var o = Objet("un");
    var p = Point { x: 1, nom: texte(2) };
    let textes = [s, match (n) { 1 => { try { give texte(3); } finally { s = texte(4); } } else => "?"; }, s];
    println("${textes} ${s}");
    let nombres = [n, match (n) { 1 => { try { give 10; } finally { n = 2; } } else => 0; }, n];
    println(nombres);
    let objets = [o, match (n) { 2 => { try { give Objet("deux"); } finally { o = Objet("trois"); } } else => o; }, o];
    println(objets.map(x => x.nom));
    let points = [p, match (n) { 2 => { try { give p; } finally { p.x = 9; p = Point { x: 5, nom: texte(5) }; } } else => p; }, p];
    println(points);
    println(compte([s, match (n) { 2 => { try { try { give s; } finally { s += "a"; } } finally { s = s; s += "b"; } } else => ""; }, s])); //! Cette ligne ne change rien : « s » y reçoit sa propre valeur.
    // Le « finally » qui entoure tout le reste ne change rien à ce qui est déjà fini.
    try { println(s + match (n) { 2 => { give "!"; } else => ""; }); } finally { s = "fini"; }
    println(s);
}
