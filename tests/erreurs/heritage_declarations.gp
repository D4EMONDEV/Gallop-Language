class A {
    private let x: int = 1;
    method f() { }
    private static var t: int = 0;
    private static method u() { }
    static var s: int = 0;
}
class B extends A {
    let x: int = 2; //! « A », dont « B » hérite, a déjà un champ « x ». Solution : donne un autre nom.
    method x() { } //! « A », dont « B » hérite, a déjà un champ « x ». Solution : donne un autre nom.
    let f: int = 1; //! « A » donne déjà une méthode « f » à « B ». Solution : donne un autre nom à ce champ.
    let s: int = 1; //! « A », dont « B » hérite, a déjà un membre « static » « s ». Solution : donne un autre nom.
    method g() { println(t); u(); t = 3; } //! Je ne connais pas le nom « t ». Pourquoi : celui de « A » est « private ». | « u » est « private » : seules les méthodes de « A » peuvent s'en servir. | Je ne connais pas le nom « t ». Pourquoi : celui de « A » est « private ».
}
class C extends C { } //! « C » ne peut pas hériter d'elle-même.
class D extends E { }
class E extends D { } //! « E » hériterait d'elle-même, à travers « D ».
class F extends Inconnu { } //! Je ne connais pas le type « Inconnu ».
interface G { }
class H extends G { } //! « G » n'est pas une classe, mais une interface. Solution : écris « implements ».
struct S { }
class T extends S { } //! « S » n'est pas une classe.
class U<X> extends X { } //! « X » n'est pas une classe.
class V extends W { }
class W extends V2 { }
class V2 extends W { method f() { } } //! « V2 » hériterait d'elle-même, à travers « W ».
