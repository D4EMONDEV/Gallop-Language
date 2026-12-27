// Les suites rangées dans une valeur : int.. et char...
let CASES = 0..9;
let DEUX = [0..1, 2..3]; //! une constante est une seule suite, pas un tableau de suites
let HASARD = 0..random(1..3); //! elle ne peut pas appeler « random »
let DEMI: int.. = 1.5..2; //! début de la suite : « int » attendu, « double » reçu
struct Boite { r: int..; }
method types(n: int, t: int[]) {
    let a: int.. = 5; //! « int.. » attendu, « int » reçu
    let b: int.. = 'a'..'c'; //! « int.. » attendu, « char.. » reçu
    let c: int[] = 0..5; //! « int[] » attendu, « int.. » reçu ; toArray() donne un tableau de ses valeurs
    let d: string = CASES; //! « string » attendu, « int.. » reçu ; utilisez string(...)
    println(t[1..2]); //! un indice est un seul « int » ; pour plusieurs éléments à la suite : slice(début, fin exclue)
    println(random(5)); //! « random » attend une suite
    println(random(t)); //! « random » attend une suite
    if (0..5) { } //! condition : « bool » attendu, « int.. » reçu
}
method fixe(r: int..) {
    r.length = 3; //! le champ « length » est déclaré avec « let »
    r[0] = 4; //! une suite ne change pas ; toArray() en fait un tableau
    r.push(3); //! « int.. » n'a pas de méthode « push » : elle ne change pas ; toArray() en fait un tableau
    println(r.first()); //! « int.. » n'a pas de méthode « first » ; la première valeur d'une suite r est r[0], et la dernière r.last()
    println(r.toList()); //! utilisez toArray()
    println(r.has(3)); //! utilisez contains(valeur)
    println(r with { length: 4 }); //! une suite ne se modifie pas ; écrivez-en une autre
    CASES = 1..2; //! « CASES »
    println(r.last(3)); //! « last() » attend 0 argument, 1 reçu
}
