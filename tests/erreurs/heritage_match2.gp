interface V { }
interface W { }
class S { }
class R extends S implements V { }
class Q { }
class P extends Q { }
class U { }
method f(v: V, s: S, q: Q, r: R) {
    match (v) { Q => { } else => { } } //! Ce cas n'arrive jamais : aucune classe n'est à la fois « V » et « Q ».
    match (v) { U => { } else => { } } //! Ce cas n'arrive jamais : « U » n'implémente pas « V ».
    match (s) { W => { } else => { } } //! Ce cas n'arrive jamais : aucune classe n'est à la fois « S » et « W ».
    match (q) { S => { } else => { } } //! Ce cas n'arrive jamais : « S » n'hérite pas de « Q ».
    match (r) { V => { } else => { } } //! Cette valeur est toujours de type « V ». Solution : écris « else ».
}
class R2 extends R { }
method g(r: R) { match (r) { V => { } S => { } R2 => { } else => { } } } //! Cette valeur est toujours de type « V ». Solution : écris « else ». | Cette valeur est toujours de type « S ». Solution : écris « else ».
class B extends Q { }
class C extends B { }
method h(q: Q) {
    let x: C = B { }; //! Pour la variable « x », j'attendais un « C », et tu donnes un « B ». Solution : retrouve la classe de l'objet avec « is », « if (x is C(c)) { ... } ».
    let g: Q = C { };
    let h: C = g; //! Pour la variable « h », j'attendais un « C », et tu donnes un « Q ». Solution : retrouve la classe de l'objet avec « is », « if (x is C(c)) { ... } ».
    let i: V = q; //! Pour la variable « i », j'attendais un « V », et tu donnes un « Q ». Pourquoi : « Q » n'implémente pas « V ».
    let j: C? = if (q == g) g else null; //! Pour la variable « j », j'attendais un « C? », et tu donnes un « Q? ». Solution : retrouve la classe de l'objet avec « is », « if (x is C(c)) { ... } ».
}
method main() { }
