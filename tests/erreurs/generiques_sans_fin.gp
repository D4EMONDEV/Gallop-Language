// Des versions qui en demandent toujours d'autres, plus grandes.
struct Paire<A, B> { a: A; b: B; }
interface Suite<T> {
    method(T?) suivant();
    method(Suite<Paire<int, T>>) numerote() { return Numerote<T> { source: this }; }
    method(T[]) tout() { let r: T[] = []; var x = suivant(); while (x != null) { r.push(x); x = suivant(); } return r; }
}
class Numerote<T> implements Suite<Paire<int, T>> {
    let source: Suite<T>; var n: int = 0;
    method(Paire<int, T>?) suivant() { let x = source.suivant(); if (x == null) { return null; } n++; return Paire { a: n, b: x }; }
}
class Mots implements Suite<string> { var i: int = 0; method(string?) suivant() { i++; return if (i < 3) "m${i}" else null; } }
class Liste<T> {
    var t: T[] = [];
    method(Liste<Paire<int, T>>) numerotee() { let r = Liste<Paire<int, T>> { }; for (let i, x in t) { r.t.push(Paire { a: i, b: x }); } return r; }
}
method sansFin<T>(x: T, n: int) { if (n > 0) { sansFin([x], n - 1); } } //! « sansFin » demande une version d'elle-même toujours plus grande : T = int[][][][][][][][][][][][][][][][][][][][][][][][][][][...
class G<T> { var suivant: G<T[]>? = null; } //! Ce type demande une version de lui-même toujours plus grande : « G<T[][][][][][][][][][][][][][][][][][][][][][][][][][][][][... ».
method main() { sansFin(1, 3); let g: G<int>? = null; } //! Ce type demande une version de lui-même toujours plus grande : « G<int[][][][][][][][][][][][][][][][][][][][][][][][][][][][... ».
