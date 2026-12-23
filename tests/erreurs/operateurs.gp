class P { let nom: string; var pv: int; method soigne(n: int) { pv += n; } }
struct S { x: int; }

method(int) f(a: int) { return a; }
method rien() {}

method main() {
    let l = !5; //! « ! » ne s'applique pas à « int »
    let m = -"s"; //! « - » ne s'applique pas à « string »
    let n = 5.0 % 2; //! ne s'applique qu'aux int
    let o = 1 / 0; //! division par zéro
    let p = "a" < "b"; //! « < » ne s'applique pas
    let q = S { x: 1 } == S { x: 1 }; //! « == » ne s'applique pas
    let r: float = 1e300; //! trop grand pour le type float
    let s = int("5"); //! conversion impossible
    let t = bool(1); //! conversion impossible
    let u = true == 1; //! « == » ne s'applique pas
    inconnu = 5; //! nom inconnu « inconnu »
    println(f); //! est une méthode
    println(P); //! est un type
    f(1).x = 2; //! n'a pas de champs
    1 + 2; //! aucun effet
}
