// Le corps d'un destructeur se vérifie comme celui d'une méthode sans résultat.
class A {
    let n: int;
    var m: int;
    destructor() { n = 2; m = 3; inconnu(); } //! « n » est déclaré avec « let » | méthode inconnue « inconnu »
}
class B {
    let a: A?;
    destructor() {
        a.m = 1; //! peut être null
        let x = a;
        if (x == null) { return 3; } //! un destructeur ne renvoie pas de valeur
        x.m = 2;
        return;
    }
}
class C { let x: int; destructor() { let y = x; return y; } } //! un destructeur ne renvoie pas de valeur
class D { destructor() { this = null; } } //! « this » ne se remplace pas
class E { let n: string; destructor() { let g = () => { n = "a"; return 1; }; } } //! « n » est déclaré avec « let »
class F {
    destructor() {
        return;
        println("après"); //! ce code ne sera jamais exécuté
    }
}
class G { private let secret: int = 1; destructor() { println(secret); } }
class H { let g: G; destructor() { println(g.secret); } } //! « secret » est « private »
method main() {
    let f = F { };
    f.destruct(); //! « F » n'a pas de méthode « destruct »
}
