method main() {
    let a = ["a": 1, "b"]; //! Il manque « : » après la clé. Solution : écris « [clé: valeur, ...] ».
    let b = ["a", "b": 1]; //! Il manque « ] » ou « , » après un élément du tableau.
    let c = ["a":]; //! Il manque une valeur ici.
    let d: int[string = []; //! Il manque « ] » après le type des clés. Solution : écris « valeur[clé] ».
    for (let k, in a) {} //! « in » est un mot de Gallop : il ne peut pas servir de nom. Solution : choisis un autre nom.
    for (let k, v of a) {} //! Il manque « in » dans l'en-tête du parcours. Solution : écris « for (let clé, valeur in dictionnaire) ».
    let e: int[-3] = []; //! Il manque un type ici.
    let f = [:]; //! Il manque une valeur ici.
}
