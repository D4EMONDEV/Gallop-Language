class A {
    let f: () => int;
    var n: int;
    constructor() {
        f = () => n; //! L'objet n'est pas encore complet, et une fonction « => » s'en sert. Solution : donne d'abord une valeur à : n.
        n = 3;
    }
}
class B {
    let f: () => int;
    constructor() {
        f = garde(() => n()); //! L'objet n'est pas encore complet, et une fonction « => » s'en sert. Solution : donne d'abord une valeur à : f. | L'objet n'est pas encore complet. Solution : donne d'abord une valeur à : f.
    }
    method(int) n() { return f(); }
    method(() => int) garde(g: () => int) { return g; }
}
class C {
    let n: int;
    constructor() {
        n = 4;
        let f = () => { n = 3; }; //! Tu ne peux plus changer « n » : il est déclaré avec « let ». Solution : déclare-le avec « var ».
        let g = () => { return this; };
    }
}
class D {
    let n: int = 3;
    let f: () => int = () => this.n; //! « this » n'existe que dans les méthodes d'un type.
    let g: (int) => int = x => { x = 3; return x; }; //! Tu ne peux pas changer le paramètre « x ». Solution : copie-le dans une « var ».
}
class E {
    let f: (int) => int;
    let m: int;
    constructor(n: int) {
        f = x => x + n; // les paramètres ne dépendent pas de l'objet
        m = f(2); // f est prête, et ne peut pas utiliser l'objet
    }
}

method main() {}
class F {
    let n: int;
    constructor() {
        let g = un; //! L'objet n'est pas encore complet, et une fonction « => » s'en sert. Solution : donne d'abord une valeur à : n.
        let h = [1].map(plus); //! L'objet n'est pas encore complet, et une fonction « => » s'en sert. Solution : donne d'abord une valeur à : n.
        n = g() + h[0];
    }
    method(int) un() { return 1; }
    method(int) plus(x: int) { return x; }
}
class G {
    var f: () => int = () => 1;
    method(int) f(a: int) { return a; } //! « G » a déjà un champ « f ».
    method(int) essai() { return this.f(1); }
}
