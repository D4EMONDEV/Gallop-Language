// Les opérateurs sur les bits attendent deux int, ou deux bool pour & | ^.
struct P { x: int; }
enum E { A, B }
let N = 3;
let NEGATIF = 1 << N - 4; //! « << » attend un nombre de bits positif, et tu donnes -1. Solution : pour décaler à droite, écris « >> ».
let ZERO = 5 >>> -1; //! « >>> » attend un nombre de bits positif, et tu donnes -1. Solution : pour décaler à gauche, écris « << ».
method f(a: int, b: int, d: double, v: bool, m: int?, s: string, c: char, p: P, e: E, l: int[]) {
    println(a & d); //! « & » ne s'applique pas à un « int » et un « double ». Solution : il faut deux int, ou deux bool.
    println(1.5 | a); //! » ne s'applique pas à un « double » et un « int ». Solution : il faut deux int, ou deux bool.
    println(a ^ v); //! « ^ » ne s'applique pas à un « int » et un « bool ». Solution : il faut deux int, ou deux bool.
    println(v << 1); //! « << » ne s'applique pas à un « bool » et un « int ». Solution : il faut deux int.
    println(a >> 2.0); //! « >> » ne s'applique pas à un « int » et un « double ». Solution : il faut deux int.
    println(v >>> v); //! « >>> » ne s'applique pas à un « bool » et un « bool ». Solution : il faut deux int.
    println(a & m); //! « & » ne marche pas avec null, et cette valeur de type « int? » peut l'être. Solution : teste-la d'abord avec « != null », ou donne une autre valeur avec « ?? ».
    println(m << 1); //! « << » ne marche pas avec null, et cette valeur de type « int? » peut l'être. Solution : teste-la d'abord avec « != null », ou donne une autre valeur avec « ?? ».
    println(s | s); //! » ne s'applique pas à un « string » et un « string ». Solution : il faut deux int, ou deux bool.
    println(c & a); //! « & » ne s'applique pas à un « char » et un « int ». Solution : il faut deux int, ou deux bool ; « int(c) » donne le code d'un caractère.
    println(e & e); //! « & » ne s'applique pas à un « E » et un « E ». Solution : il faut deux int, ou deux bool.
    println(p ^ p); //! « ^ » ne s'applique pas à un « P » et un « P ». Solution : il faut deux int, ou deux bool.
    println(l | l); //! » ne s'applique pas à un « int[] » et un « int[] ». Solution : il faut deux int, ou deux bool.
    println(~d); //! « ~ » ne s'applique pas à un « double ».
    println(~v); //! « ~ » ne s'applique pas à un « bool ». Solution : le contraire d'un bool s'écrit « ! ».
    println(!a); //! « ! » ne s'applique pas à un « int ». Solution : pour inverser ses bits, écris « ~ ».
    println(~m); //! « ~ » ne s'applique pas à un « int? ».
}
method main() { }
