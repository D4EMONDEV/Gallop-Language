// Le nom court d'un membre « static » désigne celui de la classe la plus proche qui le montre.
class A { static var g: int = 1; static method f() { println("A.f"); } private static method h() { println("A.h"); } static let M: int = 2; private static let P: int = 9; method m() { println(M); h(); } }
class D extends A { static let M: int = 3; method h() { println("D.h ${M} ${A.M} ${g}"); } static method f(x: int) { println("D.f ${x}"); } method k() { h(); f(3); A.f(); } static let P: int = 10; method p() { println(P); } }
// Une valeur fixée d'avance se sert aussi des constantes de la classe parente, par leur nom court.
class E extends D { static let N: int = M * 10; static var v: int = M + A.M; let cases: int[2] = [M, N]; }
class F extends E { static let O: int = N + M; static let QUOI: string = "O=${O}"; }
method main() { println("${E.N} ${E.v} ${E { }.cases} ${F.QUOI}"); let d = D { }; d.m(); d.h(); d.k(); d.p(); println(D.M); }
