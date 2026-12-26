// Une erreur peut interrompre n'importe quelle expression. Chaque forme est essayée en lançant une erreur au premier appel de
// « pas », puis au deuxième, et ainsi de suite : aucun objet ne doit être perdu, ni relâché deux fois.
exception Coupure { objet: Objet; numero: int; }

class Objet {
    static var reste: int = 0;      // appels avant l'erreur
    static var vivants: int = 0;
    let nom: string;
    var suivant: Objet? = null;

    constructor(nom: string) {
        this.nom = nom;
        Objet.vivants += 1;
    }
    destructor() { Objet.vivants -= 1; }

    method(string) toString() {
        pas("toString");
        return "<${nom}>";
    }
    method(Objet) meme() { pas("meme"); return this; }
    method(string) avec(autre: Objet, texte: string) { pas("avec"); return nom + autre.nom + texte; }
}

// Crée un objet, sauf si c'est le tour de l'erreur.
method(Objet) pas(nom: string) {
    Objet.reste -= 1;
    if (Objet.reste == 0) { throw Coupure { objet: Objet("erreur"), numero: nom.length }; }
    return Objet(nom);
}
method(string) mot(texte: string) { return pas(texte).nom + "!"; }
method(bool) oui(texte: string) { return pas(texte).nom != ""; }
method(int) nombre(n: int) { return pas("n${n}").nom.length + n; }

struct Paire { a: Objet; b: Objet; nom: string = mot("paire"); method changer() { a = pas("change"); b = pas("encore"); } }
struct Montre { nom: string; objet: Objet; }
enum Arbre { Feuille(objet: Objet), Noeud(gauche: Arbre, droite: Arbre), Vide }
class Boite {
    let a: Objet;
    let b: Objet = pas("defaut");
    weak var c: Objet? = null;
    var d: Objet[] = [pas("d1"), pas("d2")];
}
class Montage {
    let a: Objet = pas("champ");
    let b: Objet;
    var c: Objet?;
    static var garde: Montage? = null;
    constructor(avant: bool) {
        b = pas("b");
        c = pas("c");
        if (avant) { Montage.garde = this; }
        c = pas("d");
        pas("e");
    }
    destructor() { Objet.vivants += 0; }
}
interface Animal { method(string) cri(o: Objet); method(string) deux(o: Objet) { return cri(o) + cri(pas("deux")); } }
class Chien implements Animal { let o: Objet = pas("chien"); method(string) cri(autre: Objet) { return pas("ouaf").nom + autre.nom; } }
class Pile<T> { var t: T[] = []; method pousse(x: T) { t.push(x); pas("pousse"); } method(T) haut() { pas("haut"); return t[t.length - 1]; } }

let formes: int = 41;

method forme(n: int) {
    let o = Objet("local");
    let liste = [Objet("x"), Objet("yy"), Objet("zzz")];
    match (n) {
        0 => println([pas("a"), o, pas("b"), pas("c")].length);
        1 => { let p = Paire { a: pas("a"), b: pas("b") }; println(p.nom); }
        2 => { let a = Arbre.Noeud(Arbre.Feuille(pas("a")), Arbre.Noeud(Arbre.Feuille(pas("b")), Arbre.Feuille(pas("c")))); println(a == a); }
        3 => { let b = Boite { a: pas("a"), c: o }; println(b.d.length); }
        4 => println(o.meme().meme().avec(pas("x"), mot("texte")));
        5 => println("${pas("a").nom} ${mot("b")} ${o} ${[o, o]} ${Montre { nom: "m", objet: o }}");
        6 => { let d = ["a": pas("a"), mot("b"): pas("b"), "c": o]; println(d.length); }
        7 => { let t: Objet[3] = [pas("a"), pas("b"), pas("c")]; println(t.length); }
        8 => { let t = [pas("case"); 3]; println(t.length); }
        9 => { let t: Objet[4] = [pas("case"); 4]; println(t.length); }
        10 => println(liste.map(x => pas(x.nom)).length);
        11 => println(liste.filter(x => oui(x.nom)).length);
        12 => { liste.sortBy(x => mot(x.nom)); println(liste[0].nom); }
        13 => println(liste.find(x => pas(x.nom).nom == "yy")?.nom ?? mot("rien"));
        14 => println(liste.any(x => pas(x.nom).nom == "zzz"));
        15 => println(liste.all(x => oui(x.nom)));
        16 => { let t: Objet[3] = [liste[0], liste[1], liste[2]]; println(t.map(x => pas(x.nom)).length); }
        17 => { var t: Objet[3] = [liste[0], liste[1], liste[2]]; t.sortBy(x => -nombre(x.nom.length)); println(t[0].nom); }
        18 => { var p = Paire { a: o, b: o, nom: "p" }; p.changer(); println(p.a.nom); }
        19 => { let t = [Paire { a: o, b: o, nom: "p" }]; t[0].changer(); println(t[0].b.nom); }
        20 => { let m = Montage(false); println(m.b.nom); }
        21 => { let m = Montage(true); println(m.b.nom); }
        22 => { let a: Animal = Chien { }; println(a.deux(pas("autre"))); }
        23 => { let p = Pile<Objet> { }; p.pousse(pas("a")); p.pousse(o); println(p.haut().nom); }
        24 => { let f = (x: Objet) => { let y = pas("dans"); return y.avec(x, mot("f")); }; println(f(pas("arg"))); }
        25 => { let x = if (oui("test")) pas("vrai") else pas("faux"); println(x.nom); }
        26 => println((if (nombre(1) == 0) o else pas("non")).nom);
        27 => { let s = match (nombre(2)) { 0 => mot("zero"); 4 => mot("quatre"); else => mot("autre"); }; println(s); }
        28 => { let v: Objet? = if (oui("a")) null else o; println((v ?? pas("defaut")).avec(pas("b"), "c")); }
        29 => { for (let x in [pas("a"), pas("b"), pas("c")]) { println(pas(x.nom).nom); } }
        30 => { for (let cle, x in ["a": pas("a"), "b": pas("b")]) { println(mot(cle) + x.nom); } }
        31 => { for (let i in nombre(0)..nombre(1)) { let y = pas("tour"); println("${i} ${y.nom}"); } }
        32 => { var i = 0; while (i < nombre(-1)) { i += 1; let y = pas("w"); println(y.nom); } }
        33 => { var s = "s"; s += mot("a"); s += pas("b").nom; println(s); }
        34 => { liste[nombre(-1)] = pas("remplace"); println(liste[1].nom); }
        35 => { var d: Objet[string] = []; d[mot("a")] = pas("a"); d["b"] ??= pas("b"); d["b"] ??= pas("jamais"); println("${d}"); }
        36 => { o.suivant = pas("s"); o.suivant ??= pas("jamais"); println(o.suivant?.meme()?.avec(pas("q"), "z") ?? "rien"); }
        37 => println(oui("a") && !oui("b") || oui("c") && pas("d").nom == "d");
        38 => println(pas("a").nom + mot("b") == mot("c") || [pas("d")] == [pas("e")]);
        39 => { for (let x in liste) { if (x.nom == "yy") { continue; } match (x.nom) { "zzz" => { pas("z"); break; } else => pas("sinon"); } } }
        else => { let t = [[pas("a")], [pas("b"), pas("c")]]; println("${t}"); t[1][0] = pas("d"); println(t[1][0].nom); }
    }
}

method main() {
    var erreurs = 0;
    for (let n in 0..<formes) {
        for (let k in 1..100) {
            Objet.reste = k;
            var isDone = false;
            printf("${n}.${k} ");
            try {
                forme(n);
                isDone = true;
            } catch (e: Coupure) {
                println("coupé (${e.numero}, ${e.objet.nom})");
                erreurs += 1;
            } finally {
                Objet.reste = 0;
                Montage.garde = null;
            }
            if (Objet.vivants != 0) { println("PERDU : ${Objet.vivants}"); Objet.vivants = 0; }
            if (isDone) { break; }
        }
    }
    println("${erreurs} erreurs");
}
