class A { static var g: int = 1; static let M: int = 2; static method(int) f() { return 1; } private static let P: int = 9; }
class B extends A {
    static let X: int = f(); //! une constante est calculée avant de lancer le programme : elle ne peut pas appeler « f »
    static let Y: int = g + 1; //! une constante est calculée avant de lancer le programme : elle ne peut pas utiliser « g », qui peut changer
    static let Z: int = P; //! nom inconnu « P » ; celui de « A » est « private »
    static let W: int = M;
    static let V: int = B.M; //! « M » appartient à « A » ; écrivez A.M
}
class C { static let U: int = M; } //! nom inconnu « M » ; écrivez A.M
method main() { println(B.W); }
