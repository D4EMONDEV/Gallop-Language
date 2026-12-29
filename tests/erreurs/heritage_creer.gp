class A { let n: int; constructor(n: int) { this.n = n; } }
class B extends A { }
class C { let a: int; protected var w: int = 0; }
class D extends C { }
class E { protected constructor() { } }
class F extends E { }
class G { protected var v: int; }
class H { constructor(a: int) { } constructor(a: string) { } private constructor(b: bool) { } }
class I extends H { }
class V extends A { method f(x: int) { super(3); super.g(); super.n; let s = super; } } //! « super(...) » ne s'écrit que dans un constructeur. Pourquoi : il appelle celui de la classe parente. Solution : pour appeler sa version d'une méthode, écris « super.nom(...) ». | « A » n'a pas de méthode « g ». | « super » ne sert qu'à appeler. Solution : ce champ est aussi celui de cet objet, « this.n ». | « super » ne s'écrit pas seul. Solution : écris « super(...) » dans un constructeur, ou « super.nom(...) ».
method main() {
    let b = B { n: 1 }; //! « B » a un constructeur. Solution : crée l'objet avec « B(...) ».
    let c = C { a: 1, w: 2 }; //! « w » est « protected » : seules « C » et les classes qui en héritent peuvent s'en servir.
    let d = D { }; //! Il manque une valeur pour : a.
    let e = E(); //! Le constructeur de « E » est « protected » : seules « E » et les classes qui en héritent peuvent s'en servir.
    let f = F(); //! Le constructeur de « F » est « protected » : seules « F » et les classes qui en héritent peuvent s'en servir.
    let g = G { }; //! « G » ne se crée pas ici. Pourquoi : « v », qui est « protected », n'aurait pas de valeur.
    let i = [I(1), I("a"), I(true)]; //! Aucune méthode « I » n'accepte (bool).
    let h = D { a: 1, a: 2 }; //! Tu donnes deux fois le champ « a ».
    h.a = 4; //! Tu ne peux plus changer « a » : il est déclaré avec « let ». Solution : déclare-le avec « var ».
}
