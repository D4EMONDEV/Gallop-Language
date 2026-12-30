class K {}
struct S { x: int; }
enum D { N, M }

method main() {
    let a = ["a": 1, "b": "c"]; //! Les valeurs d'un dictionnaire doivent avoir le même type, et tu mélanges « int » et « string ».
    let b = ["a": 1, 2: 2]; //! Les clés d'un dictionnaire doivent avoir le même type, et tu mélanges « string » et « int ».
    let c = ["a": 1, "b": 2, "a": 3]; //! Cette clé est déjà présente plus haut.
    let d = [D.N: 1, D.M: 2, D.N: 3]; //! Cette clé est déjà présente plus haut.
    let e = [1.5: 2]; //! Un « double » ne peut pas servir de clé de dictionnaire. Solution : utilise un string, un int, un char, un bool, un enum sans données, une classe, ou une struct faite de ces types.
    let g = [null: 2]; //! « null » et « [] » ne peuvent pas servir de clé.
    let h = ["a": null]; //! Je n'arrive pas à deviner le type des éléments de « h ». Solution : écris-le, « h: type[] = ... », ou « type[clé] » pour un dictionnaire.
    let i: int[string] = [1, 2]; //! Pour la variable « i », j'attendais un « int[string] », et tu donnes un « int[] ».
    let j: int[] = ["a": 1]; //! Pour la variable « j », j'attendais un « int[] », et tu donnes un « int[string] ».
    let k: int[string] = ["a": 2.5]; //! Pour une valeur de dictionnaire, j'attendais un « int », et tu donnes un « double ». Solution : convertis-le avec « int(...) ».
    let l: int[string] = [1: 2]; //! Pour une clé de dictionnaire, j'attendais un « string », et tu donnes un « int ». Solution : utilise « string(...) » ou « "${...}" ».
    for (let u, v in ["b"]) { u = 1; let w: int = v; } //! Tu ne peux pas changer « u » : la boucle lui donne sa valeur à chaque tour. Solution : copie « u » dans une « var ». | Pour la variable « w », j'attendais un « int », et tu donnes un « string ».
    for (let u, u in ["k": 1]) {} //! « u » est déjà déclaré dans ce bloc. Solution : choisis un autre nom.
    for (let u, v in ["k": 1]) { u = "a"; } //! Tu ne peux pas changer « u » : c'est une copie de la clé. Solution : copie « u » dans une « var ».
    let m = ["k": K {}];
    let n: K?[string] = m; //! Pour la variable « n », j'attendais un « K?[string] », et tu donnes un « K[string] ».
    let s = ["a": S { x: 1 }];
    s["a"]!.x = 2; //! « ! » donne ici une copie : la changer ne servirait à rien. Solution : range-la dans une « var », change-la, puis remets-la à sa place.
    s["a"].x = 2; //! Cette valeur, de type « S? », est peut-être null. Solution : teste-la en la nommant, « if (let x = ...) », ou utilise « ?. », « ?? » ou « ! ».
    var t: int[string]? = m.length == 1 && false == true && a == a; //! Pour la variable « t », j'attendais un « int[string]? », et tu donnes un « bool ».
}
