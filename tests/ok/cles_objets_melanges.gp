// Des clés de plusieurs classes, et des clés dans du code générique.
interface A { method(string) n(); }
class B implements A { method(string) n() { return "b"; } }
class C implements A { method(string) n() { return "c"; } }
struct S { a: A; }
class P<K> { let d: int[K] = []; method note(k: K) { d[k] = d.get(k, 0) + 1; } method(int) de(k: K) { return d[k] ?? 0; } }
method(int) taille(d: int[A]) { return d.length; }
method(K[]) cles<K>(d: int[K]) { return d.keys(); }
method main() {
    let b = B { }; let c = C { };
    let o: int[A] = [b: 1, c: 2];
    println("${taille(o)} ${taille([B { }: 1, C { }: 2])} ${taille([b: 1])} ${o[c] ?? 0} ${o[b] ?? 0}");
    println(cles(o).map(a => a.n()));
    println(cles([b: 3]).map(a => a.n()));
    let p = P<B> { }; p.note(b); p.note(b); p.note(B { }); println("${p.de(b)} ${p.d.length}");
    let s: string[S] = [S { a: b }: "x"]; println(s[S { a: b }] ?? "?"); println(s[S { a: c }] ?? "?");
    let g: A[][A] = [c: [b], b: [c, b]]; println(g[b]?.length ?? 0);
    let vide: int[A] = []; println(vide == [b: 1]); vide[b] = 1; println(vide == [b: 1]);
    let m = [b: 1] ; println(m.contains(b));
    let deux = [[b: 1], [b: 2, B { }: 3]]; println(deux.map(d => d.length));
}
