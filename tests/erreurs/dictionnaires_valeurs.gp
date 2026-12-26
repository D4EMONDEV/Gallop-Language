class K {}
struct S { x: int; }
enum D { N, M }

method main() {
    let a = ["a": 1, "b": "c"]; //! les valeurs d'un dictionnaire doivent avoir le même type : « int » et « string »
    let b = ["a": 1, 2: 2]; //! les clés d'un dictionnaire doivent avoir le même type : « string » et « int »
    let c = ["a": 1, "b": 2, "a": 3]; //! cette clé est déjà présente plus haut
    let d = [D.N: 1, D.M: 2, D.N: 3]; //! cette clé est déjà présente plus haut
    let e = [1.5: 2]; //! pas « double »
    let g = [null: 2]; //! null et [] ne peuvent pas servir de clé
    let h = ["a": null]; //! impossible de deviner le type
    let i: int[string] = [1, 2]; //! « int[string] » attendu, « int[] » reçu
    let j: int[] = ["a": 1]; //! « int[] » attendu, « int[string] » reçu
    let k: int[string] = ["a": 2.5]; //! valeur de dictionnaire : « int » attendu, « double » reçu
    let l: int[string] = [1: 2]; //! clé de dictionnaire : « string » attendu, « int » reçu
    for (let u, v in ["b"]) { u = 1; let w: int = v; } //! n'est pas modifiable | variable « w » : « int » attendu, « string » reçu
    for (let u, u in ["k": 1]) {} //! « u »
    for (let u, v in ["k": 1]) { u = "a"; } //! n'est pas modifiable
    let m = ["k": K {}];
    let n: K?[string] = m; //! « K?[string] » attendu, « K[string] » reçu
    let s = ["a": S { x: 1 }];
    s["a"]!.x = 2; //! « ! » donne ici une copie
    s["a"].x = 2; //! peut être null
    var t: int[string]? = m.length == 1 && false == true && a == a; //! « int[string]? » attendu
}
