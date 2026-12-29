// « let » ne sert que parmi les tests d'une condition.
method(int?) moitie(n: int) { return null; }

method main() {
    if (var x = moitie(2)) { println(x); } //! Il manque « let » devant le nom de cette valeur. Solution : écris « if (let x = valeur) ».
    if (let x: int = moitie(2)) { println(x); } //! Le type ne s'écrit pas ici : c'est celui de la valeur, sans son « ? ».
    if (let x = moitie(2) || true) { println(x); } //! », je ne saurais pas si la valeur nommée par « let » existe. Solution : écris deux « if ».
    if (true || let x = moitie(2)) { println(x); } //! « let » nomme ici une valeur au mauvais endroit. Pourquoi : il s'écrit au début de la condition d'un « if » ou d'un « while », ou juste après « && ». Solution : écris « if (let x = valeur && x > 0) ».
    if (!(let x = moitie(2))) { println(x); } //! « let » nomme ici une valeur au mauvais endroit. Pourquoi : il s'écrit au début de la condition d'un « if » ou d'un « while », ou juste après « && ». Solution : écris « if (let x = valeur && x > 0) ».
    if ((let x = moitie(2)) && x > 1) { println(x); } //! « let » nomme ici une valeur au mauvais endroit. Pourquoi : il s'écrit au début de la condition d'un « if » ou d'un « while », ou juste après « && ». Solution : écris « if (let x = valeur && x > 0) ».
    if (let x) { println(x); } //! Il manque « = » après le nom. Solution : écris « if (let x = valeur) ».
    if (let x == moitie(2)) { println(x); } //! Il manque « = » après le nom. Solution : écris « if (let x = valeur) ».
    if (let = moitie(2)) { println(1); } //! Il manque le nom de la variable après « let ».
    let a = let b = moitie(2); //! « let » nomme ici une valeur au mauvais endroit. Pourquoi : il s'écrit au début de la condition d'un « if » ou d'un « while », ou juste après « && ». Solution : écris « if (let x = valeur && x > 0) ».
    println(let c = moitie(2)); //! « let » nomme ici une valeur au mauvais endroit. Pourquoi : il s'écrit au début de la condition d'un « if » ou d'un « while », ou juste après « && ». Solution : écris « if (let x = valeur && x > 0) ».
    for (var i = 0; let x = moitie(i); i++) { } //! « let » nomme ici une valeur au mauvais endroit. Pourquoi : il s'écrit au début de la condition d'un « if » ou d'un « while », ou juste après « && ». Solution : écris « if (let x = valeur && x > 0) ».
    while (let x = moitie(2) = 3) { } //! « = » donne une valeur, il ne compare pas. Solution : pour comparer, écris « == ».
    println("suite");
    absente();
}
