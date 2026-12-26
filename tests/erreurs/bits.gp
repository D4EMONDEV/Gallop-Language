// Les opérateurs sur les bits attendent deux int, ou deux bool pour & | ^.
struct P { x: int; }
enum E { A, B }
let N = 3;
let NEGATIF = 1 << N - 4; //! « << » attend un nombre de bits positif, -1 reçu ; pour décaler à droite : >>
let ZERO = 5 >>> -1; //! « >>> » attend un nombre de bits positif, -1 reçu ; pour décaler à gauche : <<
method f(a: int, b: int, d: double, v: bool, m: int?, s: string, c: char, p: P, e: E, l: int[]) {
    println(a & d); //! « & » ne s'applique pas à « int » et « double » ; il faut deux int, ou deux bool
    println(1.5 | a); //! » ne s'applique pas à « double » et « int » ; il faut deux int, ou deux bool
    println(a ^ v); //! « ^ » ne s'applique pas à « int » et « bool » ; il faut deux int, ou deux bool
    println(v << 1); //! « << » ne s'applique pas à « bool » et « int » ; il faut deux int
    println(a >> 2.0); //! « >> » ne s'applique pas à « int » et « double » ; il faut deux int
    println(v >>> v); //! « >>> » ne s'applique pas à « bool » et « bool » ; il faut deux int
    println(a & m); //! « & » : cette valeur de type « int? » peut être null ; testez-la d'abord avec « != null », ou donnez une autre valeur avec « ?? »
    println(m << 1); //! « << » : cette valeur de type « int? » peut être null ; testez-la d'abord avec « != null », ou donnez une autre valeur avec « ?? »
    println(s | s); //! » ne s'applique pas à « string » et « string » ; il faut deux int, ou deux bool
    println(c & a); //! « & » ne s'applique pas à « char » et « int » ; il faut deux int, ou deux bool ; int(c) donne le code d'un caractère
    println(e & e); //! « & » ne s'applique pas à « E » et « E » ; il faut deux int, ou deux bool
    println(p ^ p); //! « ^ » ne s'applique pas à « P » et « P » ; il faut deux int, ou deux bool
    println(l | l); //! » ne s'applique pas à « int[] » et « int[] » ; il faut deux int, ou deux bool
    println(~d); //! « ~ » ne s'applique pas à « double »
    println(~v); //! « ~ » ne s'applique pas à « bool » ; le contraire d'un bool s'écrit « ! »
    println(!a); //! « ! » ne s'applique pas à « int » ; pour inverser ses bits : ~
    println(~m); //! « ~ » ne s'applique pas à « int? »
}
method main() { }
