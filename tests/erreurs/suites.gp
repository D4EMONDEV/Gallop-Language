let ZERO = 0;
method rien() {}
method f(n: int?, m: int, d: double) {
    for (let i in 0..n) {} //! fin de la suite : « int » attendu, mais cette valeur peut être null
    for (let i in d..3) {} //! début de la suite : « int » attendu, « double » reçu
    for (let i in "a".."z") {} //! début de la suite : « int » attendu, « string » reçu | fin de la suite : « int » attendu, « string » reçu
    for (let i in 'a'..5) {} //! fin de la suite : « char » attendu, « int » reçu
    for (let i in 5..'a') {} //! début de la suite : « char » attendu, « int » reçu
    for (let i in 0..5 by 0) {} //! le pas d'une suite ne peut pas être 0
    for (let i in 0..m by ZERO) {} //! le pas d'une suite ne peut pas être 0
    for (let c in 'a'..'c' by 'b') {} //! pas de la suite : « int » attendu, « char » reçu
    for (let i in 0..5 by 1.5) {} //! pas de la suite : « int » attendu, « double » reçu
    for (let i in 5) {} //! une chaîne ou une suite, pas une valeur de type « int » ; pour compter, écrivez 0..<n
    for (let i in d) {} //! une chaîne ou une suite, pas une valeur de type « double »
    for (let i in 0..5) { i = 3; } //! « i » est déclarée avec « let » et n'est pas modifiable
    for (let i in 0..i) {} //! nom inconnu « i »
    for (let i in 0..rien()) {} //! cet appel ne renvoie aucune valeur
    for (let i in absent..5) { m.rien(); } //! nom inconnu « absent » | « int » n'a pas de méthode « rien »
    println(i); //! nom inconnu « i »
    for (let i in 5) { let s: string = i; } //! pour compter, écrivez 0..<n
}
