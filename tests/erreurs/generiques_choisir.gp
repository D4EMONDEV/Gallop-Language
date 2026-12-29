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
    println<int>(4); //! « println » n'attend aucun type entre « < » et « > ».
    affiche<int>(3); //! « affiche » n'attend aucun type entre « < » et « > ».
    let a = Simple<int> { }; //! « Simple » n'attend aucun type entre « < » et « > ».
    let b = premier<int, int>([1]); //! « premier<T> » attend 1 type, et tu en donnes 2.
    let c = premier<string>([1]); //! Pour un élément de tableau, j'attendais un « string », et tu donnes un « int ». Solution : utilise « string(...) » ou « "${...}" ».
    let d = Paire<int, string> { a: 1, b: 2 }; //! Pour le champ « b », j'attendais un « string », et tu donnes un « int ». Solution : utilise « string(...) » ou « "${...}" ».
    let e = Paire<int> { a: 1, b: 2 }; //! « Paire<A, B> » attend 2 types, et tu en donnes 1.
    let f = Option<int>.Un("a"); //! Pour la donnée « valeur » de « Un », j'attendais un « int », et tu donnes un « string ».
    let g = Option<string, int>.Rien; //! « Option<T> » attend 1 type, et tu en donnes 2.
    let h = Pile<int>.absent; //! « Pile » n'a pas de membre « static » « absent ».
    let i = Pile<int>; //! « Pile<int> » est un type, pas une valeur.
    let j = Pile<Absent> { }; //! Je ne connais pas le type « Absent ».
    let k = Boite<int>("a"); //! Pour l'argument « x » de « Boite », j'attendais un « int », et tu donnes un « string ».
    let l = Boite("a").lit<int>("b"); //! Pour l'argument « d » de « lit », j'attendais un « int », et tu donnes un « string ».
    let m = [1].map<string>(x => "a"); //! « map » n'attend aucun type entre « < » et « > ».
    let n = Option<int>.Absent; //! L'enum « Option » n'a pas de cas « Absent ».
    let o = 3;
    let p = o<int>(4); //! « o » est une variable, pas une méthode. Solution : pour comparer, ajoute des parenthèses, « (a < b) ».
    affiche(o < 3, o > (2)); //! « affiche(int) » attend 1 argument, et tu en donnes 2.
    let q = Pile<int>.MAX + Simple<int>.MAX; //! « Simple » n'attend aucun type entre « < » et « > ».
}
