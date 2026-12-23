class A {
    let f: () => int;
    var n: int;
    constructor() {
        f = () => n; //! l'objet n'est pas encore complet et une fonction « => » l'utilise ; donnez d'abord une valeur à : n
        n = 3;
    }
}
class B {
    let f: () => int;
    constructor() {
        f = garde(() => n()); //! une fonction « => » l'utilise ; donnez d'abord une valeur à : f | l'objet n'est pas encore complet
    }
    method(int) n() { return f(); }
    method(() => int) garde(g: () => int) { return g; }
}
class C {
    let n: int;
    constructor() {
        n = 4;
        let f = () => { n = 3; }; //! le champ « n » est déclaré avec « let » et n'est pas modifiable
        let g = () => { return this; };
    }
}
class D {
    let n: int = 3;
    let f: () => int = () => this.n; //! « this » n'existe que dans les méthodes d'une classe
    let g: (int) => int = x => { x = 3; return x; }; //! le paramètre « x » n'est pas modifiable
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
        let g = un; //! une fonction « => » l'utilise ; donnez d'abord une valeur à : n
        let h = [1].map(plus); //! une fonction « => » l'utilise ; donnez d'abord une valeur à : n
        n = g() + h[0];
    }
    method(int) un() { return 1; }
    method(int) plus(x: int) { return x; }
}
class G {
    var f: () => int = () => 1;
    method(int) f(a: int) { return a; } //! « G » a déjà un champ « f »
    method(int) essai() { return this.f(1); }
}
