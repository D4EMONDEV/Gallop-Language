class A { static var g: int = 1; static let M: int = 2; static method(int) f() { return 1; } private static let P: int = 9; }
class B extends A {
    static let X: int = f(); //! Une constante ne peut pas appeler « f ». Pourquoi : elle est calculée avant de lancer le programme.
    static let Y: int = g + 1; //! Une constante ne peut pas utiliser « g », qui peut changer. Pourquoi : elle est calculée avant de lancer le programme.
    static let Z: int = P; //! Je ne connais pas le nom « P ». Pourquoi : celui de « A » est « private ».
    static let W: int = M;
    static let V: int = B.M; //! « M » appartient à « A ». Solution : écris « A.M ».
}
class C { static let U: int = M; } //! Je ne connais pas le nom « M ». Solution : écris « A.M ».
method main() { println(B.W); }
