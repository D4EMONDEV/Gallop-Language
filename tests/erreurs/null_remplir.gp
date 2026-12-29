class J {
    let nom: string?; var ami: J?; var liste: int[] = []; var n: int = 0;
    static let MAX: int? = 3; //! Une constante a toujours une valeur : son type ne peut pas être « int? ».
}
struct Q { x: int?; method avance() { x ??= 1; } }
class R { var q: Q?; let q2: Q = Q { }; var t: int[3]?; }
class S {
    let a: string?;
    constructor() { a ??= "x"; } //! Tu lis le champ « a » avant de lui avoir donné une valeur. | Tu ne peux plus changer « a » : il est déclaré avec « let ». Solution : déclare-le avec « var ». | Ce constructeur peut se terminer sans donner de valeur à : a.
}
method f(p: int?, j: J, r: R, d: int[string]) {
    let n: int? = null;
    n ??= 3; //! Tu ne peux plus changer « n » : il est déclaré avec « let ». Solution : déclare-le avec « var ».
    p ??= 3; //! Tu ne peux pas changer le paramètre « p ». Solution : copie-le dans une « var ».
    var m = 3;
    m ??= 4; //! « ??= » ne sert à rien ici : « int » n'est jamais null.
    [1][0] ??= 4; //! « ??= » ne sert à rien ici : « int » n'est jamais null.
    j.nom ??= "a"; //! Tu ne peux plus changer « nom » : il est déclaré avec « let ». Solution : déclare-le avec « var ».
    var x: int? = null;
    x ??= "a"; //! Pour cette affectation, j'attendais un « int? », et tu donnes un « string ».
    let peut: int? = null;
    x ??= peut;
    println(x + 1); //! « + » ne marche pas avec null, et cette valeur de type « int? » peut l'être. Solution : teste-la d'abord avec « != null », ou donne une autre valeur avec « ?? ».
    x ??= 1;
    println(x + 1);
    x ??= null; //! « ??= null » ne change rien. Solution : donne une autre valeur que null.
    d["a"] ??= null; //! Pour cette affectation, j'attendais un « int », et tu donnes null. Solution : pour accepter null, déclare le type « int? ».
    d["a"] ??= 2.5; //! Pour cette affectation, j'attendais un « int », et tu donnes un « double ». Solution : convertis-le avec « int(...) ».
}
