class J { let nom: string = "j"; }
method rien() {}
method(int?) peut() { return null; }
method f(n: int?, t: string?, j: J?, d: int[string]) {
    let a = 3 ?? 4; //! « ?? » ne sert à rien ici : « int » n'est jamais null.
    let b = null ?? 4; //! « ?? » ne sert à rien ici : cette valeur est toujours null.
    let c = n ?? "a"; //! Les deux côtés de « ?? » doivent avoir le même type, et tu mélanges « int » et « string ».
    let e = n ?? rien(); //! Cet appel ne renvoie aucune valeur.
    let g = rien() ?? 3; //! Cet appel ne renvoie aucune valeur.
    let h: string = n ?? 3; //! Pour la variable « h », j'attendais un « string », et tu donnes un « int ». Solution : utilise « string(...) » ou « "${...}" ».
    let i = n ?? null; //! « ?? null » ne change rien. Solution : donne une autre valeur que null.
    let k: int = n ?? peut(); //! Pour la variable « k », j'attendais un « int », mais cette valeur, de type « int? », est peut-être null. Solution : teste-la en la nommant, « if (let x = ...) », ou utilise « ?? » ou « ! ».
    let l = 1 + n ?? 2; //! « + » se calcule avant « ?? ». Solution : ajoute des parenthèses, « a + (b ?? c) ».
    let m = -n ?? 2; //! « - » se calcule avant « ?? ». Solution : ajoute des parenthèses, « -(a ?? b) ».
    let o = (1 + 2) ?? 2; //! « ?? » ne sert à rien ici : « int » n'est jamais null.
    let p = !(n ?? 0); //! « ! » ne s'applique pas à un « int ». Solution : pour inverser ses bits, écris « ~ ».
    let q = d["a"] ?? absent; //! Je ne connais pas le nom « absent ».
    let r = inconnu ?? 2; //! Je ne connais pas le nom « inconnu ».
    let s = j.nom ?? "x"; //! Cette valeur, de type « J? », est peut-être null. Solution : teste-la d'abord avec « != null », ou utilise « ?. », « ?? » ou « ! ».
    n ?? 3; //! Cette ligne ne fait rien.
}
