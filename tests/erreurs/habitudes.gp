// Ce que l'on écrit par habitude, et comment Gallop le dit : le message montre quoi écrire, et l'analyse continue.
method main() {
    let n = 3; var i = 0; let t = [1, 2]; let b = true; let d: int[][string] = [];
    if (n > 5 and n < 9 or b) { println("a"); } //! « and » s'écrit « && ». Solution : écris « a && b ». | ». Solution : écris « a
    if (not b) { println("a"); } //! « not » s'écrit « ! ». Solution : écris « !b ».
    if n > 2 { println("a"); } //! Il manque « ( » après « if ». Solution : écris « if (condition) { ... } ».
    if (1 in t) { println("oui"); } //! « in » ne sert qu'à parcourir, dans un « for ». Solution : écris « t.contains(1) ».
    if (n === 3) { println("oui"); } //! Deux signes suffisent. Solution : écris « == ».
    if (n <> 3) { println("non"); } //! « <> » n'existe pas. Solution : écris « != ».
    println(n > 2 ? "grand" : "petit"); //! « ? » et « : » ne choisissent pas entre deux valeurs. Solution : écris « if (n > 2) "grand" else "petit" ».
    println(2 ** 3); //! « ** » n'existe pas. Solution : écris « pow(2, 3) ».
    println(t[i++]); //! « ++ » change une variable, et ne donne pas de valeur. Solution : écris-le sur sa propre ligne, avant ou après celle-ci.
    println(++i); //! « ++ » se met après la variable, et sur sa propre ligne. Solution : écris « i++; ».
    (d["a"] ??= []).push(3); //! « ??= » change une variable, et ne donne pas de valeur. Solution : écris-le sur sa propre ligne, avant ou après celle-ci.
    let x = (int) 3.5; //! Pour convertir une valeur, les parenthèses vont autour d'elle, pas du type. Solution : écris « int(valeur) ».
    let o = new Objet(3); //! « new » est de trop : le nom de la classe suffit. Solution : écris « Objet(...) ».
}
