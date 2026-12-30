class P { let nom: string; var pv: int; method soigne(n: int) { pv += n; } }
struct S { x: int; }

method(int) f(a: int) { return a; }
method rien() {}

method main() {
    let l = !5; //! « ! » ne s'applique pas à un « int ». Solution : pour inverser ses bits, écris « ~ ».
    let m = -"s"; //! « - » ne s'applique pas à un « string ».
    let n = 5.0 % "2"; //! « % » ne s'applique pas à un « double » et un « string ».
    let o = 1 / 0; //! On ne peut pas diviser par zéro. Pourquoi : une division par 0 n'a pas de résultat.
    let p = "a" < "b"; //! « < » ne s'applique pas à un « string » et un « string ». Solution : pour ranger des textes dans l'ordre, mets-les dans un tableau, et utilise « sort() ».
    let q = S { x: 1 } < S { x: 1 }; //! « < » ne s'applique pas à un « S » et un « S ».
    let r: float = 1e300; //! Ce nombre est trop grand pour un « float ».
    let s = int("5"); //! Je ne sais pas transformer un « string » en « int ». Solution : utilise « texte.toInt() ».
    let t = bool(1); //! Je ne sais pas transformer un « int » en « bool ».
    let u = true == 1; //! « == » ne s'applique pas à un « bool » et un « int ».
    inconnu = 5; //! Je ne connais pas le nom « inconnu ».
    println(f); //! Je ne sais pas afficher un « (int) => int ». Solution : « f » est une méthode ; pour l'appeler, écris « f() ».
    println(P); //! « P » est un type, pas une valeur.
    f(1).x = 2; //! « int » n'a pas de champs.
    1 + 2; //! Cette ligne ne fait rien.
}
