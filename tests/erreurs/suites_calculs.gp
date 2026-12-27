method absentes(n: int?, q: int..?) {
    println(q.length); //! peut être null
    println(q.map(x => x)); //! peut être null
    println(q[0]); //! peut être null
    println(random(q)); //! peut être null
    println(q?.length ?? 0);
    println(q ?? 0..9);
    println(n ?? 0..5); //! a ?? b..c se lit a ?? (b..c) ; écrivez plutôt (a ?? b)..c
}
method calculs(m: int, r: int..) {
    println(m == 0..5); //! pour savoir si cette valeur en fait partie : (0..9).contains(x), ou x is 0..9
    println(r == 0..5);
    println(r + r); //! « + » ne s'applique pas à « int.. » et « int.. »
    println(r < r); //! « < » ne s'applique pas à « int.. » et « int.. »
    println(r.contains("a")); //! « int » attendu, « string » reçu
    println(r["a"]); //! indice : « int » attendu, « string » reçu
    for (let i, x in r) { } //! une suite se parcourt avec une seule variable
    let pas = 0..5 by 0; //! le pas d'une suite ne peut pas être 0
    let vide = 5..1; //! cette suite ne contient rien ; pour reculer, ajoutez « by -1 »
    0..5; //! cette expression n'a aucun effet
}
