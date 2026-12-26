// alignLeft, alignRight et alignCenter : textes, nombres, char et bool.
struct Joueur { nom: string; score: int; }

struct Page {       // une méthode de ce nom reste celle du programme
    x: int;
    method(int) alignLeft(n: int) { return x * n; }
}

class Boite {
    var texte: string = "abc";
    var appels: int = 0;
    method(int) largeur() { appels++; texte = "autre"; return 6; }
    method(char) signe() { appels = appels * 10 + 5; return '*'; }
}

method montre(s: string) { println("[${s}] ${s.length}"); }

method textes() {
    for (let largeur in -1..6) {
        println("[${"abc".alignLeft(largeur)}] [${"abc".alignCenter(largeur)}] [${"abc".alignRight(largeur)}]");
    }
    montre("".alignLeft(3));
    montre("".alignCenter(3, '-'));
    montre("".alignRight(0));
    montre("Zoé".alignRight(6));                        // en caractères, pas en octets
    montre("Zoé".alignCenter(8, 'é'));
    montre("a".alignLeft(4, '€'));
    montre("a".alignCenter(4, '🐎'));
    montre("ligne\n".alignLeft(8, '.'));
    let vide = "x".alignRight(-9223372036854775807);
    println(vide);
    println("a".alignCenter(6, '─')[2]);
    println("é".alignRight(4, '.').indexOf("é") ?? -1);
    println("ab".alignLeft(4) == "ab  ");
}

method nombres() {
    for (let n in [0, 7, -42, 123456]) { println("[${n.alignRight(5)}] [${n.alignLeft(5)}] [${n.alignCenter(5)}]"); }
    println("[${(-5).alignRight(4, '0')}] [${7.alignRight(3, '0')}] [${(1 + 2).alignLeft(3)}]");
    let f: float = 0.1;
    println("[${2.5.alignRight(6)}] [${f.alignRight(6)}] [${(1.0 / 3).alignLeft(4)}] [${10.0.alignCenter(6)}]");
    println("[${'é'.alignCenter(4)}] [${true.alignRight(6)}] [${(1 > 2).alignLeft(6, '!')}]");
    var total = 5;
    total++;
    let texte = total.alignRight(3);
    println(texte + "|" + "${total}");
    println([1, 20, 300].map(n => n.alignRight(4)).join("|"));
    println([1.5, 22.25].map(x => x.alignLeft(6)).join("|"));
}

method facultatifs() {
    let present: int? = 3;
    let absent: int? = null;
    let nom: string? = "Max";
    println("[${present?.alignRight(4) ?? "-"}] [${absent?.alignRight(4) ?? "-"}] [${nom?.alignCenter(5) ?? "-"}]");
    if (present != null) { println("[${present.alignLeft(4)}]"); }
    println("[${(absent ?? 0).alignRight(4)}] [${present!.alignRight(2)}]");
}

method ordre() {
    let b = Boite { };
    println(b.texte.alignRight(b.largeur(), b.signe()));    // le texte est lu avant les arguments
    println("${b.texte} ${b.appels}");
    var mot = "ab";
    for (let i in 1..3) { mot = mot.alignCenter(mot.length + i, '.'); }
    println(mot);
    var ligne = "";
    ligne += "a".alignLeft(3, '.');
    ligne += 'b'.alignRight(3, '.');
    println(ligne);
    println(Page { x: 4 }.alignLeft(3));
}

method main() {
    textes();
    nombres();
    facultatifs();
    ordre();
    let joueurs = [Joueur { nom: "Zoé", score: 12 }, Joueur { nom: "Maximilien", score: 1340 }];
    for (let j in joueurs) { println("${j.nom.alignLeft(12, '.')}${j.score.alignRight(6)}"); }
}
