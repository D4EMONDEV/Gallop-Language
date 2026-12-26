// « gallop test » avec des types génériques.
struct Paire<A, B> { a: A; b: B; method(Paire<B, A>) retourne() { return Paire { a: b, b: a }; } }
class Pile<T> { var t: T[] = []; method(Pile<T>) avec(x: T) { t.push(x); return this; } }
method(T) plusGrand<T>(t: T[]) { var m = t[0]; for (let x in t) { if (x > m) { m = x; } } return m; }

test "paire" {
    check(Paire { a: 1, b: "x" }.retourne() == Paire { a: "x", b: 1 });
    check(Paire { a: 1, b: 2 }.retourne() == Paire { a: 1, b: 2 });
}

test "pile" {
    check(Pile<int> { }.avec(1).t == [1]);
}

test "plus grand" {
    check(plusGrand([3, 9, 2]) == 9);
    check(plusGrand(['a', 'z']) == 'y');
    check(plusGrand([1.5]) == 1.5);
}
