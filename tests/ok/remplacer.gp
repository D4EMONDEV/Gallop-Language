// replace change un texte partout, replaceFirst seulement la première fois.
struct Page {       // une méthode de ce nom reste celle du programme
    x: int;
    method(int) replace(a: int, b: int) { return if (x == a) b else x; }
}

class Boite {
    var texte: string = "abab";
    var trace: string = "";
    method(string) avant() { trace += "1"; texte = "perdu"; return "a"; }
    method(string) apres() { trace += "2"; return "[" + trace + "]"; }
}

method montre(s: string) { println("[${s}] ${s.length}"); }

method partout() {
    montre("pomme, poire, prune".replace(", ", " ; "));
    montre("pomme".replace("p", ""));
    montre("pomme".replace("kiwi", "figue"));
    montre("pomme".replace("pomme", ""));
    montre("pomme".replace("pommes", "x"));
    montre("".replace("a", "b"));
    montre("aaa".replace("aa", "b"));                   // de gauche à droite, sans chevauchement
    montre("aaaa".replace("a", "aa"));                  // le nouveau texte n'est pas relu
    montre("abcabc".replace("c", "").replace("ab", "abc"));
    montre("été, hiver, été".replace("é", "E"));
    montre("a-b-c".replace('-', '→'));
    montre("🐎€🐎".replace("🐎", "cheval ").replace("€", "é"));
    montre("ligne 1\nligne 2\n".replace("\n", " / "));
    montre("aXbXc".replace("X", "aXbXc"));
}

method premiere() {
    montre("nom=Zoé=Lyon".replaceFirst("=", " : "));
    montre("pomme".replaceFirst("m", ""));
    montre("pomme".replaceFirst("kiwi", "figue"));
    montre("é".replaceFirst("é", "e"));
    montre("fin fin".replaceFirst(" fin", ""));
    montre("aaa".replaceFirst('a', "aa"));
}

method usages() {
    var texte = "a.b.c";
    let copie = texte;
    texte = texte.replace(".", "/");
    println("${texte} ${copie}");
    println(texte.replace(texte, texte + texte));       // la même chaîne partout
    println(texte.replace("/", texte));
    println(texte.length + texte.replace("b", "été").length);
    let b = Boite { };
    println(b.texte.replace(b.avant(), b.apres()));     // le texte est lu avant les arguments
    println("${b.texte} ${b.trace}");
    let nom: string? = "Max";
    let absent: string? = null;
    println("${nom?.replace("M", "T") ?? "-"} ${absent?.replace("M", "T") ?? "-"}");
    println(["a b", "c"].map(s => s.replace(" ", "_")).join(","));
    println(Page { x: 4 }.replace(4, 7));
    println("l'${"été".replace("é", "è")} ${"2.50".replace('.', ',')} €");
    println("a,b".replace(",", ";") == "a;b" && "a".replace("b", "c").replaceFirst("a", "z") == "z");
    let garde = "un texte ${texte.length}".replace("un", "le");
    for (let _ in 1..3) { println(garde.replace("absent", "x") + garde.replaceFirst("absent", "x")); }  // garde reste valable
    println(garde);
    var long = "ab";
    for (let _ in 1..12) { long = long.replace("a", "aé").replace("b", "ab"); }
    println("${long.length} ${long.replace("é", "").length} ${long.replace("a", "").replace("b", "").length}");
}

method main() {
    partout();
    premiere();
    usages();
}
