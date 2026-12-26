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
    let a = Pile { }; //! impossible de deviner T ; écrivez-le, comme dans Pile<int> { ... }
    let b = Option.Rien; //! impossible de deviner T ; écrivez-le, comme dans Option<int>.Rien
    let c = Paire { a: 1, b: [] }; //! impossible de deviner B ; écrivez-le, comme dans Paire<int, string> { ... }
    let d = nouveau(); //! impossible de deviner T ; écrivez-le, comme dans nouveau<int>(...)
    nouveau(); //! impossible de deviner T ; écrivez-le, comme dans nouveau<int>(...)
    Pile { }.ajoute(3); //! impossible de deviner T ; écrivez-le, comme dans Pile<int> { ... }
    let e = [Pile { }]; //! impossible de deviner T ; écrivez-le, comme dans Pile<int> { ... }
    let f = Pile.vide(); //! impossible de deviner T ; écrivez-le, comme dans Pile<int>.vide(...)
    println(Option.Rien); //! impossible de deviner T ; écrivez-le, comme dans Option<int>.Rien
    println(Option.Rien == Option.Rien); //! impossible de deviner T ; écrivez-le, comme dans Option<int>.Rien
    let g = Sac([]); //! impossible de deviner T ; écrivez-le, comme dans Sac<int>(...)
    let h = premier([]); //! impossible de deviner T ; écrivez-le, comme dans premier<int>(...)
    memes(1, "a"); //! les valeurs données pour « T » doivent avoir le même type : « int » et « string »
    memes([1], ["a"]); //! les valeurs données pour « T » doivent avoir le même type : « int[] » et « string[] »
}
