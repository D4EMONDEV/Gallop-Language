// Classes « abstract », interfaces, « protected », membres « static » et classes parentes génériques.
interface Nomme { method(string) nom(); method(string) salut() { return "Bonjour ${nom()}"; } }
interface Age { method(int) age(); }

abstract class Etre implements Nomme, Age {
    protected let annee: int;
    method(int) age() { return 2026 - annee; }
    abstract method(string) nom();
    method(string) carte() { return "${nom()}, ${age()} ans : ${salut()}"; }
}
class Humain extends Etre {
    let prenom: string;
    constructor(prenom: string, annee: int) { this.prenom = prenom; this.annee = annee; }
    override method(string) nom() { return prenom; }
}
class Robot extends Humain implements Nomme {
    constructor(n: int) { super("R${n}", 2020); }
    override method(string) salut() { return "BIP " + super.salut(); }
    override method(int) age() { return 0; }
}
abstract class Pile<T> {
    protected let valeurs: T[] = [];
    method push(v: T) { valeurs.push(v); ajoute(v); }
    protected abstract method ajoute(v: T);
    method(T?) haut() { return if (valeurs.length > 0) valeurs[valeurs.length - 1] else null; }
}
class PileSomme extends Pile<int> {
    var somme: int = 0;
    protected override method ajoute(v: int) { somme += v; }
}
class PileTexte<K> extends Pile<K> {
    var texte: string = "";
    protected override method ajoute(v: K) { texte += "[${v}]"; }
    override method(K?) haut() { println("haut ?"); return super.haut(); }
}
class Compte { static var total: int = 0; static let MAX: int = 10; private static var cache: int = 5; static method(int) deux() { return total * 2; }
  static method(int) c() { return cache; } }
class Livret extends Compte { method ajoute() { total++; println("${total} ${MAX} ${deux()} ${Compte.c()}"); } }
method(string) decris(n: Nomme) { return match (n) { Robot(r) => "robot ${r.prenom}"; Humain(h) => "humain ${h.prenom}"; else => "?"; }; }
method(string) quoi(e: Etre?) { return match (e) { null => "rien"; Robot => "robot"; Humain => "humain"; else => "être"; }; }
// Personne n'hérite de celles-ci : leurs méthodes s'appellent quand même, sur un objet qui n'existe pas encore.
abstract class Seule {
    var n: int = 2;
    abstract method(int) vaut(x: int);
    method(int) fois2() { return vaut(n) * 2; }
}
abstract class Encore<T> extends Seule { abstract method(T) donne(); method(T) deux() { donne(); return donne(); } }
method(int) seule(s: Seule?, e: Encore<string>?) { return (s?.vaut(1) ?? 10) + (s?.fois2() ?? 20) + (e?.deux()?.length ?? 30); }

method main() {
    println(seule(null, null));
    let tous: Etre[] = [Humain("Zoé", 2000), Robot(7)];
    for (let e in tous) { println(e.carte()); println(decris(e)); println(quoi(e)); let a: Age = e; println(a.age()); }
    println(quoi(null));
    let p = PileSomme { }; p.push(3); p.push(4); println(p.somme); println(p.haut() ?? 0);
    let q: Pile<string> = PileTexte<string> { }; q.push("a"); q.push("b"); println(q.haut() ?? "?");
    match (q) { PileTexte<string>(t) => println(t.texte); else => println("autre"); }
    Livret { }.ajoute(); Livret { }.ajoute();
    let d: Etre[string] = ["a": Humain("Max", 1990)]; d["b"] = Robot(1);
    for (let k, v in d) { println("${k} ${v.nom()}"); }
    let f: (Nomme) => string = decris; println(f(Robot(3)));
    let r = Robot(9); let h: Humain = r; println(h == r); println(h.salut());
    let x: Humain? = if (r.age() == 0) r else null; println(x?.salut() ?? "non");
}
