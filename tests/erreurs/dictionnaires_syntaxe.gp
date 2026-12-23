method main() {
    let a = ["a": 1, "b"]; //! « : » attendu après la clé
    let b = ["a", "b": 1]; //! « ] » attendu
    let c = ["a":]; //! expression attendue
    let d: int[string = []; //! « ] » attendu après le type des clés
    for (let k, in a) {} //! mot-clé
    for (let k, v of a) {} //! « in » attendu
    let e: int[3] = []; //! les tableaux de taille fixe n'existent pas encore
    let f = [:]; //! expression attendue
}
