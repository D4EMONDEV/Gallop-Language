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
    premier(5); //! argument « t » de « premier » : « T[] » attendu, « int » reçu
    premier(1, 2); //! « premier(T[]) » attend 1 argument, 2 reçus
    let i: Pile<string> = Pile<int> { }; //! variable « i » : « Pile<string> » attendu, « Pile<int> » reçu
    let j: Paire<int, int> = Paire { a: 1, b: "x" }; //! variable « j » : « Paire<int, int> » attendu, « Paire<int, string> » reçu
    let k = Paire { a: 1, c: 2 }; //! « Paire » n'a pas de champ « c » | valeur manquante pour : b
    let l = change([1], x => absent); //! nom inconnu « absent »
    let m = change([], x => x); //! impossible de deviner T et U ; écrivez-les, comme dans change<int, string>(...)
    let n = null ?? Pile { }; //! « ?? » est inutile : cette valeur est toujours null
}
