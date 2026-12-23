enum Dir { Nord, Sud, Est, Ouest }
enum Jeton { Nombre(v: int), Mot(s: string), Fin }

class Boite {
    var j: Jeton = Jeton.Mot("in" + "it");
    var nom: string;
    var d: Dir;
    constructor(d: Dir) {
        this.d = d;
        match (d) { Nord => nom = "n" + ""; Sud => { nom = "s"; } else => nom = "autre"; }
    }
    method(string) vide() { j = Jeton.Fin; return "vidée"; }
}

method(string) trace(s: string) { printf("(${s})"); return s; }
method(string) deux(a: string, b: string) { return a + "/" + b; }

method(string) taille(n: int) {
    return match (n) { 0 => "zéro"; 1, 2, 3 => "peu"; -1 => "moins un"; else => "beaucoup"; };
}

method(string) lettre(c: char) {
    match (c) {
        'a', 'e', 'é' => return "voyelle";
        '\n' => return "ligne";
        else => {}
    }
    return "autre";
}

method(int) ordre(mot: string) {
    match (mot) { "un" => return 1; "deux", "zwei" => return 2; "" => return 0; else => return -1; }
}

method(string) peut(d: Dir?) {
    return match (d) { null => "null"; Nord, Sud => "vertical ${d}"; else => "horizontal ${d}"; };
}

method(string) peutTexte(s: string?) {
    match (s) { null => return "rien"; "a" => return "un a"; else => return "${s.length} lettres"; }
}

method(int) peutInt(n: int?) { return match (n) { null, 0 => -1; 5 => 50; else => n + 1; }; }

method(string) peutJeton(j: Jeton?) {
    return match (j) { Nombre(v) => "n${v}"; Mot(s) => s; Fin => "fin"; null => "null"; };
}

method(int) boucle() {
    var total = 0;
    for (var i = 0; i < 100; i++) {
        match (i % 4) {
            0 => continue;
            1 => { let s = "x" + "y"; if (i > 20) { break; } total += s.length; }
            2 => if (i == 50) { return -1; }
            else => total += i;
        }
    }
    return total;
}

method(string) cherche(js: Jeton[]) {
    for (let j in js) {
        match (j) { Mot(s) => return s; Nombre(v) => { if (v > 9) { return "grand" + "${v}"; } } Fin => break; }
    }
    return "non trouvé";
}

method main() {
    println("${taille(0)} ${taille(2)} ${taille(-1)} ${taille(9)}");
    println("${lettre('é')} ${lettre('\n')} ${lettre('z')} ${ordre("un")} ${ordre("zwei")} ${ordre("")} ${ordre("x")}");
    println("${peut(null)}, ${peut(Dir.Sud)}, ${peut(Dir.Ouest)}, ${peutTexte(null)}, ${peutTexte("a")}, ${peutTexte("été")}");
    println("${peutInt(null)} ${peutInt(0)} ${peutInt(5)} ${peutInt(7)}");
    println("${peutJeton(null)} ${peutJeton(Jeton.Nombre(4))} ${peutJeton(Jeton.Mot("m" + "ot"))} ${peutJeton(Jeton.Fin)}");
    println("${boucle()} ${cherche([Jeton.Nombre(1), Jeton.Mot("ici" + "!")])} ${cherche([Jeton.Nombre(12)])} ${cherche([Jeton.Fin, Jeton.Mot("a")])}");

    // La valeur examinée survit à la modification de sa variable.
    var j = Jeton.Mot("d'abord" + "");
    match (j) { Mot(s) => { j = Jeton.Fin; println(s); } else => println("?"); }
    let b = Boite(Dir.Sud);
    match (b.j) { Mot(s) => println("${b.vide()} ${s} ${b.nom}"); else => println("?"); }
    println("${match (b.j) { Fin => "fin"; else => "?"; }} ${Boite(Dir.Nord).nom} ${Boite(Dir.Est).nom}");
    b.j = Jeton.Mot("encore" + "");
    println(match (b.j) { Mot(s) => b.vide() + s; else => "?"; });

    // Comme valeur : seul le cas choisi est évalué, dans l'ordre.
    let vrai = true;
    println(deux(trace("1"), match (vrai) { true => trace("2"); false => trace("3"); }));
    println(match (trace("k")) { "k" => match (vrai) { false => 1; true => 2; }; else => 3; });
    let x: double? = match (b.d) { Nord => 1; Sud => null; else => 2.5; };
    let y: double = match (b.d) { Sud => 1; else => 2; };
    let f: float = match (b.d) { Sud => 0.5; else => 1; };
    let z = match (b.d) { Sud => [1, 2]; else => []; };
    println("${x == null} ${y} ${f} ${z.length} ${match (1 + 1) { 2 => 'c'; else => 'd'; }}");
    println("${vrai && match (z.length) { 2 => trace("t") == "t"; else => false; }} ${!vrai && match (1) { else => trace("jamais") == ""; }}");
}
