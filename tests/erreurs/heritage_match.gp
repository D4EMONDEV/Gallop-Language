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
    match (a) { B => { } } //! Un « match » sur un « A » doit se terminer par « else ».
    match (a) { B => { } C => { } B => { } else => { } } //! Ce cas est déjà traité plus haut. | Ce cas est déjà traité plus haut.
    match (a) { E => { } else => { } } //! Ce cas n'arrive jamais : « E » n'hérite pas de « A ».
    match (a) { A => { } else => { } } //! Cette valeur est toujours de type « A ». Solution : écris « else ».
    match (a) { I => { } else => { } } //! Ce cas n'arrive jamais : aucune classe n'est à la fois « A » et « I ».
    match (c) { C => { } else => { } } //! « match » n'a rien à distinguer : aucune classe n'hérite de « C ».
    match (e) { else => { } } //! « match » n'a rien à distinguer : aucune classe n'hérite de « E ».
    match (n) { null => { } C(x) => x.b(); D => { } } //! Un « match » sur un « A? » doit se terminer par « else ».
    match (i) { A => { } else => { } } //! Ce cas n'arrive jamais : aucune classe n'est à la fois « I » et « A ».
    match (a) { 1 => { } "x" => { } Absent => { } else => { } } //! Ce cas est de type « int », mais la valeur examinée est de type « A ». | Ce cas est de type « string », mais la valeur examinée est de type « A ». | Pour un « A », un cas est le nom d'une classe, et « Absent » n'en est pas une.
    a.b(); //! « A » n'a pas de méthode « b ». Solution : pour appeler celle de « B », retrouve d'abord cette classe, « if (x is B(b)) { ... } ».
    let b: B = a; //! Pour la variable « b », j'attendais un « B », et tu donnes un « A ». Solution : retrouve la classe de l'objet avec « is », « if (x is B(b)) { ... } ».
    let t: A[] = [B { }];
    let u: B[] = t; //! Pour la variable « u », j'attendais un « B[] », et tu donnes un « A[] ».
    let v = [B { }, D { }]; //! Je n'arrive pas à deviner le type commun à « B » et « D ». Solution : écris-le, « v: A[] = ... ».
    println(c == a, e); //! « println » attend une seule valeur, et tu en donnes 2. Solution : pour en afficher plusieurs, écris « "${a} ${b}" ».
    println(B { } == D { }); //! « == » ne s'applique pas à un « B » et un « D ».
    let w = if (c == a) c else D { }; //! Je n'arrive pas à deviner le type commun à « C » et « D ». Solution : écris-le, « w: A = ... ».
}
method main() { }
