import outils.texte;

let TAILLE = 2 * 8;
private let NOMS: string[TAILLE] = ["é"; TAILLE];

enum Forme { Point, Cercle(rayon: double) }

private class Compte {
    private var solde: int[string]? = null;
    private weak var parent: Compte?;
    constructor(n: int) { this.solde = ["é": n]; }
    private constructor() {}
    private method f() {}
    public let nom: string;
}

public method(((int, string) => bool)[]) f(x: int) {
    let a = -1 + 2 * 3 % 4 - (5 - 6) == 7 && !b || c < d;
    a.b!.c(1)[2](3);
    x--;
    for (;;) { break; }
    for (let k, v in d) { println("é${k}\n"); }
    if (a) { return; } else if (b) {} else { f(y => y); }
    match (x) {
        Forme.Cercle(r), null => x /= int(2.5);
        else => { let p = match (x) { -3 => 'a'; else => P { x: (1) }; }; }
    }
    let s = if (a) 1 else if (b) 2 else 1 + (if (c) 3 else 4);
    sort((p: P, q) => { return p; });
    let g: int?[3][4] = [[0; 4]; a + 1];
    let h: string[2][][k] = [];
    let i: int[2][N]?[N][string][M][3] = null;
    let j = a ?? b ?? 1 + 2 > 3 == c;
    let k = a?.b?.c(1, d ?? 2)?.d.e;
    a?.b();
    d[k] ??= x ?? -1;
}

private interface Animal {
    method(string) cri(fois: int, fort: bool);
    method dort();
}
interface Vide { }
class Chien implements Animal, Vide { method dort() {} }
interface Bavard {
    method(string) parle() { return cadre("bla"); }
    private method(string) cadre(t: string) { return t; }
}
class Pie implements Bavard { override method(string) parle() { return "crââ"; } }
class Porte { destructor() { ferme(this); } let nom: string; }
class Banque {
    static let MAX = 4;
    private static let NOMS: string[MAX][Banque.MAX] = [];
    static var solde: int = -1;
    static weak var suivi: Banque?;
    private static method(int) lit(x: int) { return Banque.solde + solde; }
    let a: int = 1;
}
struct Pas { static let UN = 1; x: int; static method f() {} }
struct Fiche { nom: string as "first name"; age: int as "é" = 3; }
enum Boite { Pleine(poids: int as "w", nom: string), Vide }
enum Feu { Vert, Rouge static let SUR = Feu.Vert; private static method g() {} method h() {} }
method suites(t: int[], by: int) {
    for (let i in 1..10) { }
    for (let c in 'a'..<'e' by 2) { f(); }
    for (let i in t[0] + 1..t.length - 1 by -by) { }
    for (let by in by..by by by) { }
    for (let i, x in t) { }
    f(random('a'..'e' by 2), random(1..<by), random());
    match (by) { 0..9 => { } -5..<UN, Feu.UN..(2 + 3) => { } else => { } }
}
class Pile<T> implements Suite<T, int[]> { var t: Paire<T, Pile<T>?>[] = []; constructor(x: T) { t = Paire<T, int> { a: x }; } }
enum Choix<A, B> { Rien, Un(a: A), Deux(b: B[string]) }
interface Suite<T, U> { method(T?) suivant(); }
method(Choix<A, B>) choix<A, B>(a: A, f: (A) => B) {
    let p = Pile<int?>(3); let q = Pile<Pile<int>> { }; q.lit<string>(1).va(); Choix<int, char>.Un(2); vide<int[]>();
    let r = a < b; let s = a < b && c > (d); f((a < b), c > (d)); let u = [Pile<int>, 2]; let v = a < b > c;
    match (a) { Pile<int>(x) => { } Boite<A, (int) => bool> => { } Choix.Un(y) => { } else => { } }
}
exception Panne { code: int = 1; private nom: string?; method(int) x() { return code; } }
exception Refus<T> { valeur: T; }
method risques() {
    try { throw Panne { }; } catch (e: Panne) { throw e; } catch (e: Refus<int[]>) { } catch (e) { return; } finally { f(); }
    try { } finally { }
    try { } catch (e) { }
}
abstract class Bete<T> extends Etre<T[]> implements Suite<T, int> {
    protected let nom: string; private var n: int = 1; protected static let MAX = 3;
    protected constructor(x: T) { super([x]); nom = "x"; }
    abstract method cri(); protected abstract method(T?) dort<U>(x: U);
    protected static method aide() { } protected override method range() { super.range(1, 2); println(super.a(3).b + -super.c()); }
}
class Chat extends Bete<int> { override method cri() { let f = () => super.cri(); } }
extern "outils/zip.h" { }
extern "zip.h" link "z", "m" link "c++" {
    class Zip; private class Trou;
    struct Coin { x: int; y: double = 1; z: Zip?; }
    let MAX: int; private let NOM: string?;
    method(Zip?) ouvre(nom: string, f: (int) => bool); private method ferme(z: Zip);
}
method bits() { a |= b << 2 & ~c; a >>= 1; a >>>= b >>> 1 ^ d >> 2; let p: Pile<Pile<int>>? = null; a <<= 3; }
method extern(link: int) { let extern = link; test(extern); }
method(string) DateTime.mois() { return "x"; }
private method T[].range<T>(n: int) { } method(a?) int?[].b() { } method Pile<T>.c<T>() { } method(int) int[string].d() { return 1; } method(int) (int) => bool.e() { }
method nommees() {
    if (let x = f(1) && x > 2 && let y = a ?? b) { g(); } else if (let z = c) { } else { }
    while (let l = readLine() && !l.vide()) { }
    let v = if (let x = a) x else if (a && let y = b == c) y else 3;
    let w = -a.b with { x: 1 + 2, y: b with { } } + 1; with with { with: with }.x();
}
method cas(x: Forme, is: int) {
    if (x is Rond(r) && r > 1 || x is null) { } while (!(x is Forme.Vide)) { } let b = a + 1 is -2..<MAX == c;
    let is = is is 3; let d = is(is) is "a" && t[is] is Chien<int>(_) && is.is is 'a'..'z';
}

method(int) blocDansUnMatch(n: int) {
    return match (n) { 1 => { let a = n; give a + 1; } 2 => 3; else => { return 4; } };
}
