// Le corps d'un destructeur se vérifie comme celui d'une méthode sans résultat.
class A {
    let n: int;
    var m: int;
    destructor() { n = 2; m = 3; inconnu(); } //! Tu ne peux plus changer « n » : il est déclaré avec « let ». Solution : déclare-le avec « var ». | Je ne connais pas la méthode « inconnu ».
}
class B {
    let a: A?;
    destructor() {
        a.m = 1; //! Cette valeur, de type « A? », est peut-être null. Solution : teste-la en la nommant, « if (let x = ...) », ou utilise « ?. », « ?? » ou « ! ».
        let x = a;
        if (x == null) { return 3; } //! Un destructeur ne renvoie pas de valeur. Solution : écris « return; ».
        x.m = 2;
        return;
    }
}
class C { let x: int; destructor() { let y = x; return y; } } //! Un destructeur ne renvoie pas de valeur. Solution : écris « return; ».
class D { destructor() { this = null; } } //! « this » ne se remplace pas. Solution : change ses champs.
class E { let n: string; destructor() { let g = () => { n = "a"; return 1; }; } } //! Tu ne peux plus changer « n » : il est déclaré avec « let ». Solution : déclare-le avec « var ».
class F {
    destructor() {
        return;
        println("après"); //! Ce code ne sera jamais exécuté.
    }
}
class G { private let secret: int = 1; destructor() { println(secret); } }
class H { let g: G; destructor() { println(g.secret); } } //! « secret » est « private » : seules les méthodes de « G » peuvent s'en servir.
method main() {
    let f = F { };
    f.destruct(); //! « F » n'a pas de méthode « destruct ».
}
