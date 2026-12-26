// Des types choisis là où il n'en faut pas, ou en mauvais nombre.
class Pile<T> { var t: T[] = []; static let MAX = 3; }
struct Paire<A, B> { a: A; b: B; }
enum Option<T> { Rien, Un(valeur: T) }
class Simple { }
class Boite<T> { let x: T; constructor(x: T) { this.x = x; } method(U) lit<U>(d: U) { return d; } }
method(T?) premier<T>(t: T[]) { return if (t.length > 0) t[0] else null; }
method affiche(x: int) { }
let CONSTANTE = Option<int>.Rien;
method main() {
    println<int>(4); //! « println » n'attend aucun type entre « < » et « > »
    affiche<int>(3); //! « affiche » n'attend aucun type entre « < » et « > »
    let a = Simple<int> { }; //! « Simple » n'attend aucun type entre « < » et « > »
    let b = premier<int, int>([1]); //! « premier<T> » attend 1 type, 2 donnés
    let c = premier<string>([1]); //! élément de tableau : « string » attendu, « int » reçu ; utilisez string(...) ou "${...}"
    let d = Paire<int, string> { a: 1, b: 2 }; //! champ « b » : « string » attendu, « int » reçu ; utilisez string(...) ou "${...}"
    let e = Paire<int> { a: 1, b: 2 }; //! « Paire<A, B> » attend 2 types, 1 donné
    let f = Option<int>.Un("a"); //! donnée « valeur » de « Un » : « int » attendu, « string » reçu
    let g = Option<string, int>.Rien; //! « Option<T> » attend 1 type, 2 donnés
    let h = Pile<int>.absent; //! « Pile » n'a pas de membre « static » « absent »
    let i = Pile<int>; //! « Pile<int> » est un type, pas une valeur
    let j = Pile<Absent> { }; //! type inconnu « Absent »
    let k = Boite<int>("a"); //! argument « x » de « Boite » : « int » attendu, « string » reçu
    let l = Boite("a").lit<int>("b"); //! argument « d » de « lit » : « int » attendu, « string » reçu
    let m = [1].map<string>(x => "a"); //! « map » n'attend aucun type entre « < » et « > »
    let n = Option<int>.Absent; //! l'enum « Option » n'a pas de cas « Absent »
    let o = 3;
    let p = o<int>(4); //! « o » est une variable, pas une méthode ; pour comparer, ajoutez des parenthèses : (a < b)
    affiche(o < 3, o > (2)); //! « affiche(int) » attend 1 argument, 2 reçus
    let q = Pile<int>.MAX + Simple<int>.MAX; //! « Simple » n'attend aucun type entre « < » et « > »
}
