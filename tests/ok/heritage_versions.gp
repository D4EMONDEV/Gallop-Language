// Constructeurs reçus à travers des versions de classes génériques, sur plusieurs niveaux.
class A<T> { let x: T; constructor(x: T) { this.x = x; } constructor(x: T, n: int) { this.x = x; println("n ${n}"); } method(T) lis() { return x; } }
class B<T> extends A<T[]> { method(int) combien() { return x.length; } }
class C extends B<int> { }
class D extends C { override method(int[]) lis() { println("D"); return super.lis(); } }
class E<T> extends D { let y: T? = null; }
class F<U> extends A<U> { let z: U; constructor(z: U) { this.z = z; super(z, 3); } }
class G extends F<bool> { constructor() { super(true); } }
abstract class H<T> extends A<T> { abstract method(T) autre(); }
class I extends H<string> { override method(string) autre() { return lis() + "!"; } }
method(T) voir<T>(a: A<T>) { return a.lis(); }
method main() {
    println(C([1, 2]).combien());
    println(voir(D([3], 4)));
    println(E<string>([5, 6, 7]).combien());
    println(voir(G()));
    println(I("i").autre());
    let t: A<int[]>[] = [C([1]), D([2]), B([3]), E<char>([4]), A([[5]][0])];
    for (let a in t) { println(match (a) { E<char>(e) => "E ${e.combien()}"; D(d) => "D ${d.lis()}"; C => "C"; B<int> => "B"; else => "A"; }); }
}
