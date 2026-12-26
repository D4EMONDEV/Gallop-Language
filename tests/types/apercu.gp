let COTE = 2;
private let DEMI: float = 0.1;
let COULEURS: Couleur[COTE] = [Couleur.Bleu; 2];
let FONDS = COULEURS;
enum Couleur { Rouge, Bleu }
enum Forme { Rond(r: double), Vide
    method(bool) vide() { return match (this) { Vide => true; Rond(r) => r == 0; }; }
    method(Forme) moi() { let f = () => this; return if (vide()) this else f(); }
}
class P {
    let nom: string = "a" + 'b';
    var n: float = 2;
    method(int) f(x: int) { return x; }
    method essai() {
        var total = 0;
        let g = f;
        let h = [3, 4.5].map(x => x * 2);
        [1, 2].filter(estPair).sort();
        let k: (int) => double? = x => { total += x; return if (x > 1) x else null; };
        match (Forme.Rond(1)) { Rond(r) => println(r + total + g(1)); Vide => { return; } }
        for (let c in nom) { n += 1; if (c == 'a') { break; } else { continue; } }
        this.f(h.length);
    }
}
struct Pas {
    n: int;
    method avance() { n++; }
    method(bool) loin() { return [n].any(x => x > this.n); }
    method deux() { avance(); this.avance(); }
}
struct Grille {
    cases: int[COTE][3] = [[0; COTE + 1]; 2];
    teinte: Couleur = COULEURS[COTE - 1];
    noms: string?[2];
    method pose(l: int, c: int) { cases[l][c]++; cases[0].sort(); }
    method(string) texte() { return cases.map(ligne => ligne.map(x => string(x)).join(" ")).join("/") + "${cases[1].length}"; }
}
interface Animal { method(string) cri(); method(Animal?) ami(a: Animal?); }
interface Nageur { method nage(); }
class Chien implements Animal, Nageur {
    var suivi: Animal?;
    weak var maître: Animal?;
    method nage() { }
    method(string) cri() { return "Ouaf"; }
    method(Animal?) ami(a: Animal?) { suivi = a; return suivi; }
}
class Chat implements Animal { method(string) cri() { return "Miaou"; } method(Animal?) ami(a: Animal?) { return this; } }
method animaux(c: Chien, a: Animal) {
    let tous: Animal[] = [c, Chat { }, a];
    let peut: Animal? = if (tous[0] == c) c else c.ami(Chat { });
    match (peut) { null => { return; } Chien(x) => x.nage(); Nageur => { } else => println(peut.cri()); }
    let crie = a.cri;
    a.ami(c)!.ami(null);
    println(match (a) { Chien => crie(); Chat(x) => x.cri(); else => "?"; });
}
interface Bavard {
    method(string) mot();
    method(string) parle() { return cadre(mot()); }
    method(Bavard) moi() { let f = () => this; return f(); }
    private method(string) cadre(t: string) { return t; }
}
class Pie implements Bavard { method(string) mot() { return "crââ"; } method(string) deux() { return parle() + this.parle(); } }
class Muet implements Bavard { method(string) mot() { return ""; } override method(string) parle() { return "..."; } }
class Porte { let nom: string; destructor() { if (nom == "") { return; } println("fin de ${nom}"); } }
class Banque {
    static let MAX = COTE + 1;
    static let NOMS: string[MAX] = ["a"; MAX];
    private static var solde: int = MAX * 2;
    static var taux: float? = 1;
    static var part: double = MAX;
    static weak var suivi: Banque?;
    static var tous: Banque[] = [];
    static var pages: double[][string] = ["a": [1, 2.5], "b": [0; MAX - 1], "c": []];
    let rang: int[Banque.MAX] = [suivant(); MAX];
    static method(int) suivant() { solde++; return Banque.solde; }
    static method(Banque) cree(n: int) { let b = Banque { }; b.range(); suivi = b; return b; }
    method range() { tous.push(this); let f = suivant; let g = Banque.cree; g(f()); }
    method(string) lit(x: int) { return match (x) { MAX => "max"; Feu.SUR => "sûr"; else => NOMS[0]; }; }
}
enum Feu { Vert, Rouge static let SUR = 7; static var actuel: Feu = Feu.Vert; method(bool) est() { return this == actuel; } }
method(double) secours(p: P?, n: int?, d: double[string]) {
    var x: double? = null;
    x ??= n ?? 1;
    d["a"] ??= x;
    p?.essai();
    let nom = p?.nom ?? (if (n == null) "?" else "!");
    let taille: int? = p?.nom?.length;
    return taille ?? n ?? 2.5;
}
method bavards(p: Pie, b: Bavard) { println(p.parle() + b.parle()); let f = p.parle; }
method suites(t: string[], d: int[string], c: char) {
    for (let i in 0..<t.length by 2) { println(t[i]); }
    println(random(1..t.length by 2));
    let hasard = "${random()}" + t.pick();
    t.shuffle();
    let f: float = 2.5;
    println(round(f) + max(t.length, pow(2, 3)) + sqrt(f) * max(f, 3));
    for (let x in 'a'..c) { if (x == 'c') { break; } }
    for (let i, x in t) { for (let j, y in x) { println(i + j); } }
    for (let k in d) { for (let k, v in d) { println(v); } }
    println(match (c) { 'a'..<'e', 'z' => 1; 'é' => 2; else => 3; });
    match (t.length) { 0..Banque.MAX => { return; } -3..<0 => println(); else => { } }
}
private method(bool) estPair(x: int) { return x % 2 == 0; }
method main() { P { nom: "x" }.essai(); let g = Grille { noms: ["a", null] }; let t = [g; 2]; t[1].pose(0, 2); while (true) { } }
struct Duo<A, B> { a: A; b: B; method(Duo<B, A>) tourne() { return Duo { a: b, b: a }; } method(A) jamais() { return a; } }
enum Peut<T> { Rien, Un(x: T) }
interface Source<T> { method(T?) lit(); method(int) taille() { return 0; } }
class Texte implements Source<char> { method(char?) lit() { return null; } }
class Tas<T> implements Source<T> { private var t: T[] = []; constructor(x: T) { t.push(x); } method(T?) lit() { return if (t.length > 0) t[0] else null; } }
method(Peut<U>) change<T, U>(x: T?, f: (T) => U) { return if (x != null) Peut.Un(f(x)) else Peut.Rien; }
method generiques() {
    let d = Duo { a: 1, b: "x" }; println(d.tourne().a);
    let s: Source<int> = Tas(3); println(s.lit() ?? 0); println(Tas<double>(3).taille());
    let p: Peut<double> = Peut.Un(1);
    println(change(d.a, n => n > 0) == Peut.Rien);
    let f: (int?, (int) => string) => Peut<string> = change;
}
exception Panne { code: int; nom: string? = null; }
exception Refus<T> { valeur: T; }
method(int) risques(p: Panne?) {
    var nom = p?.nom;
    try {
        if (p != null) { throw p; }
        throw Refus { valeur: "x" };
    } catch (e: Panne) { nom = e.nom; println(e.code); }
    catch (e: Refus<string>) { println(e.valeur); throw e; }
    catch (e) { println("${e}"); return 1; }
    finally { println(nom ?? "?"); }
    return 2;
}
abstract class Bete implements Bruit {
    protected let nom: string; private var age: int = 1; protected static var total: int = 0;
    protected constructor(nom: string) { this.nom = nom; total++; }
    constructor(age: int) { nom = "?"; this.age = age; }
    abstract method(string) cri(); method(int) vieux() { return age; }
}
interface Bruit { method(string) cri(); method(bool) fort() { return cri().length > 3; } }
class Lion extends Bete { var vies: int = 9; override method(string) cri() { return nom; } }
class Lionceau extends Lion {
    let mere: Lion; constructor(mere: Lion) { this.mere = mere; super(mere.nom); }
    override method(string) cri() { return super.cri() + mere.cri(); } override method(bool) fort() { return super.fort() || total > 2; }
}
class Tiroir<T> { let x: T; constructor(x: T) { this.x = x; } method(T) ouvre() { return x; } }
class Coffre extends Tiroir<string> { override method(string) ouvre() { return super.ouvre() + "!"; } }
method betes(b: Bete, t: Tiroir<string>?) {
    let c = Lion(4); let d: Bete = Lionceau(c); println(b == c); println(d.vieux() + Lion(3).vieux());
    match (b) { Lionceau(x) => println(x.mere.vies); Lion => { } else => { } }
    let bruits: Bruit[] = [c, d, b]; println((t ?? Coffre("s")).ouvre());
}

extern "math.h" link "m" {
    let M_PI: double;
    let INFINITY: float;
    method(double) cbrt(x: double);
}

extern "stdio.h" {
    class FILE;
    private method(int) fclose(f: FILE?);
}

extern "apercu.c" {
    struct div_t { quot: int; rem: int = 0; }
    method parcours(f: ((int) => int)?, t: div_t[]);
}

method enC(f: FILE?) {
    let x = cbrt(M_PI) + INFINITY;
    fclose(f);
    parcours(n => n + 1, [div_t { quot: 1 }]);
    parcours(null, []);
    if (f != null) { fclose(f); }
    let racine = cbrt;
}

method(string) DateTime.enMots() { return "${month} ${this.year} ${addDays(1).enMots()}"; }
method(T?) T[].dernier<T>() { return if (length > 0) this[length - 1] else null; }
method(string) Bavard.crie() { return mot() + parle(); }
method Coin.pousse() { x++; this.x += 1; pousse(); }

struct Coin { x: int; nom: string?; }
class Noeud { let valeur: int; var suite: Noeud?; }

method nouveautes(c: Coin, n: Noeud, b: Bavard) {
    if (let nom = c.nom && nom.length > 2 && let s = n.suite) { println(nom + "${s.valeur}"); }
    while (let suite = n.suite) { n.suite = suite.suite; }
    let v = if (let nom = c.nom) nom.length else 0;
    var d = c with { x: v };
    let m = n with { suite: n, valeur: 2 };
    d.pousse();
    println(now().enMots() + b.crie());
    println([1, 2].dernier() ?? 3);
    let chiffres = "06 12".filter(x => x >= '0' && x <= '9');
    println(chiffres.any(x => x == '0') && chiffres.all(x => x != ' '));
    println(chiffres.find(x => x > '0') ?? '-');
    let masque = 1 << 4 | v & ~3;
    println(masque.toHex(4) + "${masque.lowestBit() ?? 0}");
    if ((masque >>> 2 == 4) ^ chiffres.any(x => x == '1')) { println(masque.countBits()); }
}

enum Plat { Soupe(sel: int), Fruit(nom: string, prix: double), Rien }

method suite(p: Plat, q: Plat?, b: Bavard, cles: int[Noeud], n: Noeud, octets: int[]) {
    if (p is Soupe(sel) && sel > 2) { println(sel); }
    if (q is Fruit(nom, _) && (n.suite != null || nom is "kiwi")) { println(nom); }
    let vide = q is null || p is Rien;
    println(vide && p is Soupe(s) && s is 1..9);
    while (q is Rien) { return; }
    cles[n] = cles.get(n, 0) + 1;
    for (let k, v in cles) { println(k.valeur + v); }
    octets.pushLittleDouble(1.5, 4);
    println(octets.littleDoubleAt(octets.last(), 4));
    println(makeExecutable("lance"));
}

method(double) blocDansUnMatch(n: int) {
    return match (n) { 1 => { let a = n; give a; } 2 => 3.5; else => { return 4; } };
}
