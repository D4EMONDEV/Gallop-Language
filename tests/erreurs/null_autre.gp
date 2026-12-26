class J { let nom: string = "j"; }
method rien() {}
method(int?) peut() { return null; }
method f(n: int?, t: string?, j: J?, d: int[string]) {
    let a = 3 ?? 4; //! « ?? » est inutile : « int » n'est jamais null
    let b = null ?? 4; //! « ?? » est inutile : cette valeur est toujours null
    let c = n ?? "a"; //! les deux côtés de « ?? » doivent avoir le même type : « int » et « string »
    let e = n ?? rien(); //! cet appel ne renvoie aucune valeur
    let g = rien() ?? 3; //! cet appel ne renvoie aucune valeur
    let h: string = n ?? 3; //! variable « h » : « string » attendu, « int » reçu
    let i = n ?? null; //! « ?? null » ne change rien : donnez une autre valeur que null
    let k: int = n ?? peut(); //! mais cette valeur peut être null
    let l = 1 + n ?? 2; //! « + » se calcule avant « ?? » ; ajoutez des parenthèses : a + (b ?? c)
    let m = -n ?? 2; //! « - » se calcule avant « ?? » ; ajoutez des parenthèses : -(a ?? b)
    let o = (1 + 2) ?? 2; //! « ?? » est inutile : « int » n'est jamais null
    let p = !(n ?? 0); //! « ! » ne s'applique pas à « int »
    let q = d["a"] ?? absent; //! « absent »
    let r = inconnu ?? 2; //! « inconnu »
    let s = j.nom ?? "x"; //! cette valeur de type « J? » peut être null ; testez-la avec « != null », ou utilisez « ?. »
    n ?? 3; //! cette expression n'a aucun effet
}
