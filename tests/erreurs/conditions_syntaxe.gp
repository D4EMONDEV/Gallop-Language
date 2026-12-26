// « let » ne sert que parmi les tests d'une condition.
method(int?) moitie(n: int) { return null; }

method main() {
    if (var x = moitie(2)) { println(x); } //! une condition nomme sa valeur avec « let » : if (let x = valeur)
    if (let x: int = moitie(2)) { println(x); } //! ce type ne s'écrit pas ici : c'est celui de la valeur, sans son « ? »
    if (let x = moitie(2) || true) { println(x); } //! on ne saurait pas si la valeur nommée par « let » existe
    if (true || let x = moitie(2)) { println(x); } //! « let » nomme une valeur au début de la condition d'un « if » ou d'un « while », ou juste après « && » : if (let x = valeur && x > 0)
    if (!(let x = moitie(2))) { println(x); } //! « let » nomme une valeur au début de la condition d'un « if » ou d'un « while », ou juste après « && » : if (let x = valeur && x > 0)
    if ((let x = moitie(2)) && x > 1) { println(x); } //! « let » nomme une valeur au début de la condition d'un « if » ou d'un « while », ou juste après « && » : if (let x = valeur && x > 0)
    if (let x) { println(x); } //! « = » attendu après le nom : if (let x = valeur)
    if (let x == moitie(2)) { println(x); } //! « = » attendu après le nom : if (let x = valeur)
    if (let = moitie(2)) { println(1); } //! nom de variable attendu après « let »
    let a = let b = moitie(2); //! « let » nomme une valeur au début de la condition d'un « if » ou d'un « while », ou juste après « && » : if (let x = valeur && x > 0)
    println(let c = moitie(2)); //! « let » nomme une valeur au début de la condition d'un « if » ou d'un « while », ou juste après « && » : if (let x = valeur && x > 0)
    for (var i = 0; let x = moitie(i); i++) { } //! « let » nomme une valeur au début de la condition d'un « if » ou d'un « while », ou juste après « && » : if (let x = valeur && x > 0)
    while (let x = moitie(2) = 3) { } //! une comparaison s'écrit « == »
    println("suite");
    absente();
}
