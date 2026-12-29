method(int?) lis() { return 3; }
method(int) a() {
    let a = lis() ?? { println("vide"); }; //! Ce bloc peut finir sans donner de valeur. Solution : termine ce chemin par « give valeur; », ou va-t'en avec « return », « throw », « break » ou « continue ».
    let b = lis() ?? { if (a == 2) { give 3; } println("x"); }; //! Ce bloc peut finir sans donner de valeur. Solution : termine ce chemin par « give valeur; ».
    let c = lis() ?? { give "texte"; }; //! Les deux côtés de « ?? » doivent avoir le même type, et tu mélanges « int » et « string ».
    let d = a ?? { return 3; }; //! « ?? » ne sert à rien ici : « int » n'est jamais null.
    let e = lis() ?? { break; }; //! « break » ne s'écrit que dans une boucle.
    let f = lis() ?? { while (true) { println("sans fin"); } };
    let g = lis() ?? { let k = 3; return k; };
    return k; //! Je ne connais pas le nom « k ».
}
class P { let x: int = lis() ?? { return 3; }; } //! « return » ne s'écrit que dans une méthode.
let Z = 3 ?? { give 4; }; //! Une constante ne peut pas utiliser « ?? ». Pourquoi : elle est calculée avant de lancer le programme.
method main() { let court = (s: string) => s.toInt() ?? { return 2; }; println(court("a")); } //! « return » ne s'écrit que dans une fonction à accolades. Solution : écris « x => { ... } ».
