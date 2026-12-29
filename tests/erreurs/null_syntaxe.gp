class J { var ami: J?; method f() {} }
method f(t: string?) {
    let a: int?? = null; //! Ce type accepte déjà null. Solution : un seul « ? » suffit.
    let b = t?.; //! Il manque un nom après « ?. ».
    let c = t?.[0]; //! Il manque un nom après « ?. ».
    let d = t ?? ; //! Il manque une valeur ici.
    let e = (x => t ??= "a"); //! Dans une fonction courte, on ne peut pas changer une variable. Solution : ajoute des accolades, « x => { ... } ».
    t ??; //! Il manque une valeur ici.
    let y = t ??= 3; //! « ??= » change une variable, et ne donne pas de valeur. Solution : écris-le sur sa propre ligne, avant ou après celle-ci.
    let z = ?? 3; //! Il manque une valeur ici.
    let w = t ??? 3; //! Il manque une valeur ici.
}
method g(x: int???) {} //! Ce type accepte déjà null. Solution : un seul « ? » suffit.
