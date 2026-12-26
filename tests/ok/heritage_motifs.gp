// Un motif peut être une classe parente ou une interface, dès qu'une classe héritière est les deux.
interface V { method v(); }
interface W { }
interface Z<T> { }
class S { }
class R extends S implements V { method v() { println("v"); } }
class Q { }
class P extends Q { }
class G<T> extends Q implements Z<T> { }
method f(v: V, s: S, q: Q, r: R, z: Z<int>) {
    match (v) { S => println("S"); else => println("?"); }
    match (s) { V(x) => x.v(); else => println("pas V"); }
    match (q) { Z<int> => println("Z"); P => println("P"); else => println("Q"); }
    match (z) { Q => println("Q"); else => println("?"); }
}
method main() { f(R { }, S { }, G<int> { }, R { }, G<int> { }); f(R { }, R { }, G<string> { }, R { }, G<int> { }); }
