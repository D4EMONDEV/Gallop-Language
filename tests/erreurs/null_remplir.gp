class J {
    let nom: string?; var ami: J?; var liste: int[] = []; var n: int = 0;
    static let MAX: int? = 3; //! une constante a toujours une valeur
}
struct Q { x: int?; method avance() { x ??= 1; } }
class R { var q: Q?; let q2: Q = Q { }; var t: int[3]?; }
class S {
    let a: string?;
    constructor() { a ??= "x"; } //! le champ « a » est lu avant d'avoir reçu | « a » est déclaré avec « let » | sans donner de valeur
}
method f(p: int?, j: J, r: R, d: int[string]) {
    let n: int? = null;
    n ??= 3; //! « n » est déclarée avec « let » et n'est pas modifiable
    p ??= 3; //! « p »
    var m = 3;
    m ??= 4; //! « ??= » est inutile : « int » n'est jamais null
    [1][0] ??= 4; //! « ??= » est inutile : « int » n'est jamais null
    j.nom ??= "a"; //! le champ « nom » est déclaré avec « let » et n'est pas modifiable
    var x: int? = null;
    x ??= "a"; //! affectation : « int? » attendu, « string » reçu
    let peut: int? = null;
    x ??= peut;
    println(x + 1); //! cette valeur de type « int? » peut être null
    x ??= 1;
    println(x + 1);
    x ??= null; //! « ??= null » ne change rien : donnez une autre valeur que null
    d["a"] ??= null; //! affectation : « int » ne peut pas être null
    d["a"] ??= 2.5; //! affectation : « int » attendu, « double » reçu
}
