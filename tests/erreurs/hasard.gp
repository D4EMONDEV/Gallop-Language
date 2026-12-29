// random tire dans une suite écrite entre ses parenthèses.
class Jeu { let random: int = 1; }
method f(t: int[], n: int) {
    println(random(1, 6)); //! « random » attend une suite, ou rien du tout. Solution : écris « random(1..6) », ou « random() » pour un nombre à virgule entre 0 et 1.
    println(random(6)); //! « random » attend une suite, ou rien du tout. Solution : écris « random(1..6) », ou « random() » pour un nombre à virgule entre 0 et 1.
    println(random(1..6, 2)); //! « random » attend une suite, ou rien du tout. Solution : écris « random(1..6) », ou « random() » pour un nombre à virgule entre 0 et 1.
    println(random(t)); //! « random » attend une suite, ou rien du tout. Solution : écris « random(1..6) », ou « random() » pour un nombre à virgule entre 0 et 1.
    println(random(6..1)); //! « random » n'a rien à tirer dans une suite vide. Solution : le plus petit s'écrit en premier.
    println(random(1..<1)); //! « random » n'a rien à tirer dans une suite vide.
    println(random(1..6 by -1)); //! « random » n'a rien à tirer dans une suite vide. Pourquoi : son pas va dans l'autre sens.
    println(random(1..6 by 0)); //! Le pas d'une suite ne peut pas être 0. Pourquoi : elle n'avancerait jamais.
    println(random(1.0..2.5)); //! « random » tire dans une suite de nombres entiers. Solution : pour un nombre à virgule, écris « début + random() * (fin - début) ».
    println(random(1..2.5)); //! « random » tire dans une suite de nombres entiers. Solution : pour un nombre à virgule, écris « début + random() * (fin - début) ».
    println(random(-1.5..n)); //! « random » tire dans une suite de nombres entiers. Solution : pour un nombre à virgule, écris « début + random() * (fin - début) ».
    println(random(1..'a')); //! Pour le début de la suite, j'attendais un « char », et tu donnes un « int ».
    println(random(1.."b")); //! Pour la fin de la suite, j'attendais un « int », et tu donnes un « string ».
    println(random(1..n by 'a')); //! Pour le pas de la suite, j'attendais un « int », et tu donnes un « char ».
    let x: int = random(); //! Pour la variable « x », j'attendais un « int », et tu donnes un « double ». Solution : pour un nombre entier, écris « random(1..6) ».
    let c: int = random('a'..'c'); //! Pour la variable « c », j'attendais un « int », et tu donnes un « char ».
    let s: string = random(1..6); //! Pour la variable « s », j'attendais un « string », et tu donnes un « int ». Solution : utilise « string(...) » ou « "${...}" ».
    random(1..6) = 3; //! Tu changes ici une copie, qui disparaît aussitôt. Solution : range d'abord le résultat dans une « var ».
    println(Jeu { }.random + random(n..<n) + random(1..6));
}
