// Des tableaux écrits sur place qui n'ont aucun type commun, même en regardant leur contenu.

interface Animal { }
class Chat implements Animal { }
class Chien implements Animal { }

method main() {
    let v = [1, 2];
    println([[1], [null], ["a"]]);          //! Les éléments d'un tableau doivent avoir le même type, et tu mélanges « int[] » et « string[] ».
    println([v, [null]]);                   //! Les éléments d'un tableau doivent avoir le même type, et tu mélanges « int[] » et « [null] ».
    println([v, [[null]]]);                 //! Les éléments d'un tableau doivent avoir le même type, et tu mélanges « int[] » et « [[null]] ».
    println([v, ["a": null]]);              //! Les éléments d'un tableau doivent avoir le même type, et tu mélanges « int[] » et « [string: null] ».
    println([v, [null; 3]]);                //! Les éléments d'un tableau doivent avoir le même type, et tu mélanges « int[] » et « [null] ».
    println([v, if (v.length > 0) [null] else []]);     //! Les éléments d'un tableau doivent avoir le même type, et tu mélanges « int[] » et « [null] ».
    println([v, [1, null]]);                //! Les éléments d'un tableau doivent avoir le même type, et tu mélanges « int[] » et « int?[] ».
    println([v, [[Chat { }, Chien { }]]]);  //! Les éléments d'un tableau doivent avoir le même type, et tu mélanges « int[] » et « Animal[][] ».
    println([[1], ["a": 1]]);               //! Les éléments d'un tableau doivent avoir le même type, et tu mélanges « int[] » et « int[string] ».
    println([["a": 1], [1: null]]);         //! Les éléments d'un tableau doivent avoir le même type, et tu mélanges « int[string] » et « [int: null] ».
    println([[1], 2, [null]]);              //! Les éléments d'un tableau doivent avoir le même type, et tu mélanges « int[] » et « int ».

    let a: int[][] = [[null], [1]];         //! Pour un élément de tableau, j'attendais un « int », et tu donnes null. Solution : pour accepter null, déclare le type « int? ».
    let b: int?[][] = [[null], ["a"], [1]]; //! Les éléments d'un tableau doivent avoir le même type, et tu mélanges « string[] » et « int[] ».
    let c: int?[][] = [[null], v];          //! Les éléments d'un tableau doivent avoir le même type, et tu mélanges « int[] » et « [null] ».
    let d: int?[1][2] = [[null], [1, 2]];   //! Pour la variable « d », un « int?[1][2] » attend 1 valeur, et tu en donnes 2.
    let e: string?[][] = [[null], [1]];     //! Pour un élément de tableau, j'attendais un « string? », et tu donnes un « int? ».
    let f = [[null], []];                   //! Je n'arrive pas à deviner le type des éléments de « f ». Solution : écris-le, « f: type[] = ... », ou « type[clé] » pour un dictionnaire.
    let g = [[Chat { }], [Chien { }], [null]];  //! Je n'arrive pas à deviner le type commun à « Chat » et « Chien ». Solution : écris-le, « g: Animal?[][] = ... ».
}
