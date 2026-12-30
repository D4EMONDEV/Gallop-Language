// Un calcul entre des nombres connus qui sort des int, et les mauvais usages de wrap.
let GRAND = 9223372036854775807; let PETIT = -9223372036854775807 - 1;
let A = GRAND + 1; //! 9223372036854775807 + 1 est trop grand pour un « int ». Pourquoi : un « int » s'arrête à 9223372036854775807. Solution : prends un « double » : il va bien plus loin, mais arrondit les grands nombres.
let B = PETIT - 1; //! -9223372036854775808 - 1 est trop petit pour un « int ». Pourquoi : un « int » commence à -9223372036854775808. Solution : prends un « double » : il va bien plus loin, mais arrondit les grands nombres.
let C = 4000000000 * -4000000000; //! 4000000000 * -4000000000 est trop petit pour un « int ». Pourquoi : un « int » commence à -9223372036854775808. Solution : prends un « double » : il va bien plus loin, mais arrondit les grands nombres.
let D = -PETIT; //! -(-9223372036854775808) est trop grand pour un « int ». Pourquoi : un « int » s'arrête à 9223372036854775807. Solution : prends un « double » : il va bien plus loin, mais arrondit les grands nombres.
let E = PETIT / -1; //! -9223372036854775808 / -1 est trop grand pour un « int ». Pourquoi : un « int » s'arrête à 9223372036854775807. Solution : prends un « double » : il va bien plus loin, mais arrondit les grands nombres.
let F = A + 1; // déjà signalé
let G = wrap(5); //! Une constante ne peut pas appeler « wrap ». Pourquoi : elle est calculée avant de lancer le programme.

method f(t: int[], d: double, x: int) {
    println(3037000500 * 3037000500); //! 3037000500 * 3037000500 est trop grand pour un « int ». Pourquoi : un « int » s'arrête à 9223372036854775807. Solution : prends un « double » : il va bien plus loin, mais arrondit les grands nombres.
    println(-GRAND - 2); //! -9223372036854775807 - 2 est trop petit pour un « int ». Pourquoi : un « int » commence à -9223372036854775808. Solution : prends un « double » : il va bien plus loin, mais arrondit les grands nombres.
    println(wrap()); //! « wrap » attend 1 argument, et tu n'en donnes pas. Solution : écris « wrap(calcul) ».
    println(wrap(x, 2)); //! « wrap » attend 1 argument, et tu en donnes 2. Solution : écris « wrap(calcul) ».
    println(wrap("a")); //! « wrap » attend un nombre, et tu donnes un « string ».
    println(wrap(d * 3)); //! « wrap » laisse un calcul sur des « int » aller trop loin, et celui-ci donne un « double ». Solution : retire « wrap ».
    wrap(x + 1); //! « wrap » ne change pas le nombre qu'on lui donne, elle en calcule un autre. Solution : garde le résultat, « x = wrap(...) ».
    println(wrap(3037000500 * 3037000500) + 3.5 * GRAND);
}
method main() {}
