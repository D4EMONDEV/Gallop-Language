interface V { }
interface W { }
class S { }
class R extends S implements V { }
class Q { }
class P extends Q { }
class U { }
method f(v: V, s: S, q: Q, r: R) {
    match (v) { Q => { } else => { } } //! ce cas n'arrive jamais : aucune classe n'est à la fois « V » et « Q »
    match (v) { U => { } else => { } } //! ce cas n'arrive jamais : « U » n'implémente pas « V »
    match (s) { W => { } else => { } } //! ce cas n'arrive jamais : aucune classe n'est à la fois « S » et « W »
    match (q) { S => { } else => { } } //! ce cas n'arrive jamais : « S » n'hérite pas de « Q »
    match (r) { V => { } else => { } } //! cette valeur est toujours de type « V » ; écrivez « else »
}
class R2 extends R { }
method g(r: R) { match (r) { V => { } S => { } R2 => { } else => { } } } //! cette valeur est toujours de type « V » ; écrivez « else » | cette valeur est toujours de type « S » ; écrivez « else »
class B extends Q { }
class C extends B { }
method h(q: Q) {
    let x: C = B { }; //! variable « x » : « C » attendu, « B » reçu ; « is » permet de retrouver la classe d'un objet : if (x is C(c)) { ... }
    let g: Q = C { };
    let h: C = g; //! variable « h » : « C » attendu, « Q » reçu ; « is » permet de retrouver la classe d'un objet : if (x is C(c)) { ... }
    let i: V = q; //! variable « i » : « V » attendu, « Q » reçu ; « Q » n'implémente pas « V »
    let j: C? = if (q == g) g else null; //! variable « j » : « C? » attendu, « Q? » reçu ; « is » permet de retrouver la classe d'un objet : if (x is C(c)) { ... }
}
method main() { }
