// Des données qui ne vont pas ensemble, ou avec le type attendu.
class Pile<T> { var t: T[] = []; method ajoute(x: T) { t.push(x); } static method(Pile<T>) vide() { return Pile { }; } }
class Sac<T> { let t: T[]; constructor(t: T[]) { this.t = t; } }
struct Paire<A, B> { a: A; b: B; }
enum Option<T> { Rien, Un(valeur: T) }
method(T?) premier<T>(t: T[]) { return if (t.length > 0) t[0] else null; }
method(T) nouveau<T>() { return premier([])!; }
method(U[]) change<T, U>(t: T[], f: (T) => U) { let r: U[] = []; for (let x in t) { r.push(f(x)); } return r; }
method memes<T>(a: T, b: T) { }
method main() {
    premier(5); //! Pour l'argument « t » de « premier », j'attendais un « T[] », et tu donnes un « int ».
    premier(1, 2); //! « premier(T[]) » attend 1 argument, et tu en donnes 2.
    let i: Pile<string> = Pile<int> { }; //! Pour la variable « i », j'attendais un « Pile<string> », et tu donnes un « Pile<int> ».
    let j: Paire<int, int> = Paire { a: 1, b: "x" }; //! Pour la variable « j », j'attendais un « Paire<int, int> », et tu donnes un « Paire<int, string> ».
    let k = Paire { a: 1, c: 2 }; //! « Paire » n'a pas de champ « c ». | Il manque une valeur pour : b.
    let l = change([1], x => absent); //! Je ne connais pas le nom « absent ».
    let m = change([], x => x); //! Je n'arrive pas à deviner T et U. Solution : écris-les, comme dans « change<int, string>(...) ».
    let n = null ?? Pile { }; //! « ?? » ne sert à rien ici : cette valeur est toujours null.
}
