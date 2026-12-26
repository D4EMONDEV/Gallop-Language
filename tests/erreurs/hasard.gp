// random tire dans une suite écrite entre ses parenthèses.
class Jeu { let random: int = 1; }
method f(t: int[], n: int) {
    println(random(1, 6)); //! « random » attend une suite, comme random(1..6), ou rien du tout pour un nombre à virgule entre 0 et 1
    println(random(6)); //! « random » attend une suite
    println(random(1..6, 2)); //! « random » attend une suite
    println(random(t)); //! « random » attend une suite
    println(random(6..1)); //! « random » n'a rien à tirer dans une suite vide ; le plus petit s'écrit en premier
    println(random(1..<1)); //! « random » n'a rien à tirer dans une suite vide
    println(random(1..6 by -1)); //! dans une suite vide : son pas va dans l'autre sens
    println(random(1..6 by 0)); //! le pas d'une suite ne peut pas être 0
    println(random(1.0..2.5)); //! pour un nombre à virgule : début + random() * (fin - début)
    println(random(1..2.5)); //! pour un nombre à virgule : début + random() * (fin - début)
    println(random(-1.5..n)); //! pour un nombre à virgule : début + random() * (fin - début)
    println(random(1..'a')); //! début de la suite : « char » attendu, « int » reçu
    println(random(1.."b")); //! fin de la suite : « int » attendu, « string » reçu
    println(random(1..n by 'a')); //! pas de la suite : « int » attendu, « char » reçu
    let x: int = random(); //! « int » attendu, « double » reçu ; pour un nombre entier : random(1..6)
    let c: int = random('a'..'c'); //! « int » attendu, « char » reçu
    let s: string = random(1..6); //! « string » attendu, « int » reçu ; utilisez string(...)
    random(1..6) = 3; //! affectation dans une copie temporaire
    println(Jeu { }.random + random(n..<n) + random(1..6));
}
