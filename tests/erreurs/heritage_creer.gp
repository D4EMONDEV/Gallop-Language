class A { let n: int; constructor(n: int) { this.n = n; } }
class B extends A { }
class C { let a: int; protected var w: int = 0; }
class D extends C { }
class E { protected constructor() { } }
class F extends E { }
class G { protected var v: int; }
class H { constructor(a: int) { } constructor(a: string) { } private constructor(b: bool) { } }
class I extends H { }
class V extends A { method f(x: int) { super(3); super.g(); super.n; let s = super; } } //! « super(...) » appelle le constructeur de la classe parente, et ne s'écrit que dans un constructeur ; pour appeler sa version d'une méthode : super.nom(...) | « A » n'a pas de méthode « g » | « super » ne sert qu'à appeler ; ce champ est aussi celui de cet objet : this.n | « super » s'écrit super(...), dans un constructeur, ou super.nom(...)
method main() {
    let b = B { n: 1 }; //! « B » a un constructeur ; créez l'objet avec B(...)
    let c = C { a: 1, w: 2 }; //! « w » est « protected » : seules « C » et les classes qui en héritent peuvent s'en servir
    let d = D { }; //! valeur manquante pour : a
    let e = E(); //! le constructeur de « E » est « protected » : seules « E » et les classes qui en héritent peuvent s'en servir
    let f = F(); //! le constructeur de « F » est « protected » : seules « F » et les classes qui en héritent peuvent s'en servir
    let g = G { }; //! « G » ne se crée pas ici : « v », qui est « protected », n'aurait pas de valeur
    let i = [I(1), I("a"), I(true)]; //! aucune surcharge de « I » n'accepte (bool)
    let h = D { a: 1, a: 2 }; //! champ « a » donné deux fois
    h.a = 4; //! le champ « a » est déclaré avec « let » et n'est pas modifiable
}
