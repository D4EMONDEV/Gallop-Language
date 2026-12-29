// Les suites rangées dans une valeur : int.. et char...
let CASES = 0..9;
let DEUX = [0..1, 2..3]; //! Une constante est une seule suite, pas un tableau de suites.
let HASARD = 0..random(1..3); //! Une constante ne peut pas appeler « random ». Pourquoi : elle est calculée avant de lancer le programme.
let DEMI: int.. = 1.5..2; //! Pour le début de la suite, j'attendais un « int », et tu donnes un « double ». Solution : convertis-le avec « int(...) ».
struct Boite { r: int..; }
method types(n: int, t: int[]) {
    let a: int.. = 5; //! Pour la variable « a », j'attendais un « int.. », et tu donnes un « int ».
    let b: int.. = 'a'..'c'; //! Pour la variable « b », j'attendais un « int.. », et tu donnes un « char.. ».
    let c: int[] = 0..5; //! Pour la variable « c », j'attendais un « int[] », et tu donnes un « int.. ». Solution : « toArray() » donne un tableau de ses valeurs.
    let d: string = CASES; //! Pour la variable « d », j'attendais un « string », et tu donnes un « int.. ». Solution : utilise « string(...) » ou « "${...}" ».
    println(t[1..2]); //! Un indice est un seul « int ». Solution : pour plusieurs éléments à la suite, écris « slice(début, fin exclue) ».
    println(random(5)); //! « random » attend une suite, ou rien du tout. Solution : écris « random(1..6) », ou « random() » pour un nombre à virgule entre 0 et 1.
    println(random(t)); //! « random » attend une suite, ou rien du tout. Solution : écris « random(1..6) », ou « random() » pour un nombre à virgule entre 0 et 1.
    if (0..5) { } //! Pour la condition, j'attendais un « bool », et tu donnes un « int.. ».
}
method fixe(r: int..) {
    r.length = 3; //! Tu ne peux plus changer « length » : il est déclaré avec « let ». Solution : déclare-le avec « var ».
    r[0] = 4; //! Une suite ne change pas. Solution : « toArray() » en fait un tableau.
    r.push(3); //! « int.. » n'a pas de méthode « push ». Pourquoi : une suite ne change pas. Solution : « toArray() » en fait un tableau.
    println(r.first()); //! « int.. » n'a pas de méthode « first ». Solution : la première valeur d'une suite r est « r[0] », et la dernière « r.last() ».
    println(r.toList()); //! « int.. » n'a pas de méthode « toList ». Solution : utilise « toArray() ».
    println(r.has(3)); //! « int.. » n'a pas de méthode « has ». Solution : utilise « contains(valeur) ».
    println(r with { length: 4 }); //! Une suite ne se modifie pas. Solution : écris-en une autre.
    CASES = 1..2; //! Tu ne peux pas changer « CASES » : c'est une constante.
    println(r.last(3)); //! « last() » n'attend aucun argument, et tu en donnes 1.
}
