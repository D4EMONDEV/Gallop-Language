class J { var ami: J?; method f() {} }
method f(t: string?) {
    let a: int?? = null; //! ce type accepte déjà null : un seul « ? » suffit
    let b = t?.; //! nom attendu après « ?. »
    let c = t?.[0]; //! nom attendu après « ?. »
    let d = t ?? ; //! expression attendue
    let e = (x => t ??= "a"); //! une affectation s'écrit entre accolades
    t ??; //! expression attendue
    let y = t ??= 3; //! « ; » attendu
    let z = ?? 3; //! expression attendue
    let w = t ??? 3; //! expression attendue
}
method g(x: int???) {} //! ce type accepte déjà null
