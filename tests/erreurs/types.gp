class P { let nom: string; var pv: int; method soigne(n: int) { pv += n; } }
struct S { x: int; }

method(int) f(a: int) { return a; }
method rien() {}

method main() {
    let a: int = "x"; //! « int » attendu, « string » reçu
    let b: int = 2.5; //! conversion explicite : int(...)
    let c: string = 5; //! utilisez string(...)
    let d = rien(); //! ne renvoie aucune valeur
    let e = null; //! impossible de deviner le type
    let g: Inconnu = 1; //! type inconnu « Inconnu »
    let h: void = 1; //! « void » n'est valide que comme type de retour
    let i: void? = 1; //! « void » n'est valide que comme type de retour
    var j: int; //! valeur initiale
    println("a" + 1); //! utilisez l'interpolation
    println("${S { x: 1 }.y}"); //! « S » n'a pas de champ « y »
    println(P { nom: "a", pv: 1 }); //! ne peut pas être affichée
    if (1) {} //! condition : « bool » attendu
    let k = 1 && true; //! opérande de « && »
}
