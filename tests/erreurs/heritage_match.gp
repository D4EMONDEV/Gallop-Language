class A { method seul() { } }
class B extends A { method b() { } }
class C extends B { }
class D extends A { }
class E { }
interface I { }
class F implements I { }
class G { }
class H extends G { }
method f(a: A, c: C, e: E, n: A?, i: I) {
    match (a) { B => { } } //! un « match » sur « A » doit se terminer par « else »
    match (a) { B => { } C => { } B => { } else => { } } //! ce cas est déjà traité plus haut | ce cas est déjà traité plus haut
    match (a) { E => { } else => { } } //! ce cas n'arrive jamais : « E » n'hérite pas de « A »
    match (a) { A => { } else => { } } //! cette valeur est toujours de type « A » ; écrivez « else »
    match (a) { I => { } else => { } } //! ce cas n'arrive jamais : aucune classe n'est à la fois « A » et « I »
    match (c) { C => { } else => { } } //! aucune classe n'hérite de « C » : « match » n'a rien à distinguer
    match (e) { else => { } } //! aucune classe n'hérite de « E » : « match » n'a rien à distinguer
    match (n) { null => { } C(x) => x.b(); D => { } } //! un « match » sur « A? » doit se terminer par « else »
    match (i) { A => { } else => { } } //! ce cas n'arrive jamais : aucune classe n'est à la fois « I » et « A »
    match (a) { 1 => { } "x" => { } Absent => { } else => { } } //! ce motif est de type « int », mais la valeur examinée est de type « A » | ce motif est de type « string », mais la valeur examinée est de type « A » | un motif sur « A » est le nom d'une classe ; « Absent » n'en est pas un
    a.b(); //! « A » n'a pas de méthode « b » ; pour appeler celle de « B », retrouvez d'abord cette classe : if (x is B(b)) { ... }
    let b: B = a; //! variable « b » : « B » attendu, « A » reçu ; « is » permet de retrouver la classe d'un objet : if (x is B(b)) { ... }
    let t: A[] = [B { }];
    let u: B[] = t; //! variable « u » : « B[] » attendu, « A[] » reçu
    let v = [B { }, D { }]; //! le type commun à « B » et « D » ne se devine pas ; précisez-le : v: A[] = ...
    println(c == a, e); //! « println » attend une seule valeur ; pour en afficher plusieurs, utilisez l'interpolation "${...}"
    println(B { } == D { }); //! « == » ne s'applique pas à « B » et « D »
    let w = if (c == a) c else D { }; //! le type commun à « C » et « D » ne se devine pas ; précisez-le : w: A = ...
}
method main() { }
