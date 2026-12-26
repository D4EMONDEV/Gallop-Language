// Des tableaux écrits sur place qui n'ont aucun type commun, même en regardant leur contenu.

interface Animal { }
class Chat implements Animal { }
class Chien implements Animal { }

method main() {
    let v = [1, 2];
    println([[1], [null], ["a"]]);          //! « int[] » et « string[] »
    println([v, [null]]);                   //! « int[] » et « [null] »
    println([v, [[null]]]);                 //! « int[] » et « [[null]] »
    println([v, ["a": null]]);              //! « int[] » et « [string: null] »
    println([v, [null; 3]]);                //! « int[] » et « [null] »
    println([v, if (v.length > 0) [null] else []]);     //! « int[] » et « [null] »
    println([v, [1, null]]);                //! « int[] » et « int?[] »
    println([v, [[Chat { }, Chien { }]]]);  //! « int[] » et « Animal[][] »
    println([[1], ["a": 1]]);               //! « int[] » et « int[string] »
    println([["a": 1], [1: null]]);         //! « int[string] » et « [int: null] »
    println([[1], 2, [null]]);              //! « int[] » et « int »

    let a: int[][] = [[null], [1]];         //! « int » ne peut pas être null ; déclarez le type « int? »
    let b: int?[][] = [[null], ["a"], [1]]; //! « string[] » et « int[] »
    let c: int?[][] = [[null], v];          //! « int[] » et « [null] »
    let d: int?[1][2] = [[null], [1, 2]];   //! attend 1 valeur, 2 reçues
    let e: string?[][] = [[null], [1]];     //! « string? » attendu, « int? » reçu
    let f = [[null], []];                   //! impossible de deviner le type des éléments de « f »
    let g = [[Chat { }], [Chien { }], [null]];  //! précisez-le : g: Animal?[][] = ...
}
