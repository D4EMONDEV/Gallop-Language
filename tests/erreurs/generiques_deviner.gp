// Des types que l'on ne peut pas deviner, ou des données qui se contredisent.
class Pile<T> { var t: T[] = []; method ajoute(x: T) { t.push(x); } static method(Pile<T>) vide() { return Pile { }; } }
class Sac<T> { let t: T[]; constructor(t: T[]) { this.t = t; } }
struct Paire<A, B> { a: A; b: B; }
enum Option<T> { Rien, Un(valeur: T) }
method(T?) premier<T>(t: T[]) { return if (t.length > 0) t[0] else null; }
method(T) nouveau<T>() { return premier([])!; }
method(U[]) change<T, U>(t: T[], f: (T) => U) { let r: U[] = []; for (let x in t) { r.push(f(x)); } return r; }
method memes<T>(a: T, b: T) { }
method main() {
    let a = Pile { }; //! Je n'arrive pas à deviner T. Solution : écris-le, comme dans « Pile<int> { ... } ».
    let b = Option.Rien; //! Je n'arrive pas à deviner T. Solution : écris-le, comme dans « Option<int>.Rien ».
    let c = Paire { a: 1, b: [] }; //! Je n'arrive pas à deviner B. Solution : écris-le, comme dans « Paire<int, string> { ... } ».
    let d = nouveau(); //! Je n'arrive pas à deviner T. Solution : écris-le, comme dans « nouveau<int>(...) ».
    nouveau(); //! Je n'arrive pas à deviner T. Solution : écris-le, comme dans « nouveau<int>(...) ».
    Pile { }.ajoute(3); //! Je n'arrive pas à deviner T. Solution : écris-le, comme dans « Pile<int> { ... } ».
    let e = [Pile { }]; //! Je n'arrive pas à deviner T. Solution : écris-le, comme dans « Pile<int> { ... } ».
    let f = Pile.vide(); //! Je n'arrive pas à deviner T. Solution : écris-le, comme dans « Pile<int>.vide(...) ».
    println(Option.Rien); //! Je n'arrive pas à deviner T. Solution : écris-le, comme dans « Option<int>.Rien ».
    println(Option.Rien == Option.Rien); //! Je n'arrive pas à deviner T. Solution : écris-le, comme dans « Option<int>.Rien ».
    let g = Sac([]); //! Je n'arrive pas à deviner T. Solution : écris-le, comme dans « Sac<int>(...) ».
    let h = premier([]); //! Je n'arrive pas à deviner T. Solution : écris-le, comme dans « premier<int>(...) ».
    memes(1, "a"); //! Les valeurs données pour « T » doivent avoir le même type, et tu mélanges « int » et « string ».
    memes([1], ["a"]); //! Les valeurs données pour « T » doivent avoir le même type, et tu mélanges « int[] » et « string[] ».
}
