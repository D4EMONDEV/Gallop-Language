method(int?) lis() { return 3; }
method(int) a() {
    let a = lis() ?? { println("vide"); }; //! ce bloc peut finir sans donner de valeur ; terminez ce chemin par « give valeur; », ou en s'en allant
    let b = lis() ?? { if (a == 2) { give 3; } println("x"); }; //! ce bloc peut finir sans donner de valeur ; terminez ce chemin par « give valeur; »
    let c = lis() ?? { give "texte"; }; //! les deux côtés de « ?? » doivent avoir le même type
    let d = a ?? { return 3; }; //! « ?? » est inutile
    let e = lis() ?? { break; }; //! « break » hors d'une boucle
    let f = lis() ?? { while (true) { println("sans fin"); } };
    let g = lis() ?? { let k = 3; return k; };
    return k; //! nom inconnu « k »
}
class P { let x: int = lis() ?? { return 3; }; } //! « return » ne s'écrit que dans une méthode
let Z = 3 ?? { give 4; }; //! une constante est calculée avant de lancer le programme
method main() { let court = (s: string) => s.toInt() ?? { return 2; }; println(court("a")); } //! « return » ne s'écrit que dans une fonction à accolades
