abstract class A {
    abstract method f();
    let n: int;
    constructor(n: int) {
        this.n = n;
        f(); //! « A » est « abstract » : dans son constructeur, l'objet ne sait pas encore faire « f() » ; seuls ses champs sont utilisables
        let h = () => n + this.n; //! « A » est « abstract » : dans son constructeur, l'objet ne sait pas encore faire « f() » ; seuls ses champs sont utilisables
        println(this.n + h());
    }
}
class B extends A { override method f() { super.f(); } } //! « f() » est « abstract » dans « A » : il n'y a rien à appeler
abstract class C extends A { abstract method(int) g(x: int); }
class D extends C { override method f() { } method(int) g(x: int) { return x; } } //! « C » demande cette méthode ; écrivez « override method »
class E extends C { override method f() { } } //! il manque à « E » ce que demande « C » : override method(int) g(x: int)
interface K { method k(); method(int) l() { return 1; } }
abstract class L implements K { } //! il manque à « L » ce que demande « K » : method k() ; pour le demander aux classes qui héritent d'elle, écrivez « abstract method »
abstract class M implements K { abstract method k(); }
class N extends M { } //! il manque à « N » ce que demande « M » : override method k()
class O extends M { override method k() { } override method(int) l() { return super.l(); } }
abstract class P { method f() { } }
method main() {
    let a = A(1); //! « A » est « abstract » ; créez un objet d'une classe qui en hérite
    let c = C(1); //! « C » est « abstract » ; créez un objet d'une classe qui en hérite
    let m = M { }; //! « M » est « abstract » ; créez un objet d'une classe qui en hérite
    let p = P { }; //! « P » est « abstract » ; créez un objet d'une classe qui en hérite
    let l = [O { }, B(1)]; //! les éléments d'un tableau doivent avoir le même type : « O » et « B », qui n'ont ni classe parente ni interface en commun
}
