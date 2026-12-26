// x is Cas : un motif de match, seul, comme condition.
enum Forme { Rond(r: int), Carre(c: int), Texte(s: string), Vide }
enum Dir { Nord, Sud, Est }
interface Animal { method(string) cri(); }
class Chien implements Animal { let nom: string; method(string) cri() { return "ouaf"; } }
class Chat implements Animal { method(string) cri() { return "miaou"; } }
class Boite { let f: Forme; let a: Animal; var d: Dir = Dir.Nord; }

method(Forme) forme(n: int) { return if (n % 4 == 0) Forme.Rond(n) else if (n % 4 == 1) Forme.Carre(n) else if (n % 4 == 2) Forme.Texte("t" + "${n}") else Forme.Vide; }
method(Forme?) peut(n: int) { return if (n > 5) null else forme(n); }
method(bool) grand(f: Forme) { return f is Rond(r) && r > 10; }
method(int) sort(f: Forme) { if (f is Texte(s) && s.length > 1) { return s.length; } return -1; }

method main() {
    let f = Forme.Rond(12);
    let vide = f is Vide;
    println("${vide} ${f is Rond} ${grand(f)} ${grand(Forme.Rond(3))} ${grand(Forme.Vide)}");
    if (f is Rond(r)) { println(r); }
    if (f is Rond(r) && r > 10) { println("grand ${r}"); } else { println("non"); }
    if (f is Carre(c) && c > 10) { println("carré ${c}"); } else { println("pas carré"); }
    for (let i in 0..7) {
        if (forme(i) is Texte(s)) { println("texte ${s}"); }
        else if (forme(i) is Rond(r) && r > 0) { println("rond ${r}"); }
        else { println("autre ${i}"); }
    }
    println(sort(forme(2)) + sort(forme(3)));
    let rex: Animal = Chien { nom: "Rex" };
    if (rex is Chien(c)) { println(c.nom); }
    if (!(rex is Chat)) { println("pas un chat"); }
    let b = Boite { f: Forme.Texte("abc"), a: rex };
    if (b.f is Texte(s) && b.a is Chien(c) && c.nom == "Rex") { println(s + c.nom); }
    println(b.d is Nord || b.d is Sud);
    b.d = Dir.Est;
    println("${b.d is Nord || b.d is Sud} ${b.d is Est}");
    let p = peut(9); let q = peut(2);
    println("${p is Texte} ${q is Texte} ${p is null} ${q is null}");
    if (q is Texte) { println(match (q) { Texte(s) => s; else => "?"; }); }
    if (q is Texte(s)) { println(s + s); }
    var i = 0;
    while (forme(i) is Rond(r) && r < 10 || i < 0) { i += 4; }
    println(i);
    i = 0;
    while (forme(i) is Rond(r) && r < 10) { i += 4; if (r == 4) { continue; } if (r > 100) { break; } }
    println(i);
    let file = [Forme.Rond(1), Forme.Rond(2), Forme.Vide, Forme.Rond(3)];
    i = 0;
    while (file[i] is Rond(r)) { println("file ${r}"); i++; }       // un autre cas arrête la boucle
    println(i);
    for (var k = 0; forme(k) is Rond(r) && r < 20; k += 4) { println("k${k} r${r}"); }
    println("${5 is 1..9} ${'c' is 'a'..'z'} ${"PNG" is "PNG"} ${-3 is -3} ${true is true}");
    let t = [forme(0), forme(1), forme(2), forme(3)];
    println(t.filter(x => x is Rond || x is Vide).length);
    println(t.map(x => if (x is Rond(r)) r else if (x is Texte(s)) s.length else -1));
    println(t.any(x => x is Carre(c) && c == 1));
    println(t[2] is Texte(s) && s == "t2" || t[0] is Carre);
    let z: int? = null; let n = z ?? 4 is 4;
    println(n);
    let is = 3;
    println(is + 1);
    var v: Forme = Forme.Texte("original" + "${i}");
    if (v is Texte(s)) { v = Forme.Vide; println(s); }
    let fs = if (v is Vide) "vide" else "plein";
    println(fs);

    // Une suite de tests entre parenthèses ne change rien aux noms qu'elle donne.
    let r12 = Forme.Rond(12); let c4: Forme? = Forme.Carre(4);
    println(if (r12 is Rond(r) && (c4 is Carre(c) && c > 3)) "oui ${r * c}" else "non");
    println(!((r12 is Rond(r) && r > 12) || false));
    println(true && (c4 is Carre(c) && (r12 is Rond(r) && r > c)));
}
