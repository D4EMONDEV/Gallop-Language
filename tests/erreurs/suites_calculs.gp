method absentes(n: int?, q: int..?) {
    println(q.length); //! Cette valeur, de type « int..? », est peut-être null. Solution : teste-la d'abord avec « != null », ou utilise « ?. », « ?? » ou « ! ».
    println(q.map(x => x)); //! Cette valeur, de type « int..? », est peut-être null. Solution : teste-la d'abord avec « != null », ou utilise « ?. », « ?? » ou « ! ».
    println(q[0]); //! Cette valeur, de type « int..? », est peut-être null. Solution : teste-la d'abord avec « != null », ou utilise « ?? » ou « ! ».
    println(random(q)); //! Cette valeur, de type « int..? », est peut-être null. Solution : teste-la d'abord avec « != null », ou utilise « ?? » ou « ! ».
    println(q?.length ?? 0);
    println(q ?? 0..9);
    println(n ?? 0..5); //! « a ?? b..c » se lit « a ?? (b..c) ». Solution : écris « (a ?? b)..c ».
}
method calculs(m: int, r: int..) {
    println(m == 0..5); //! « == » ne s'applique pas à un « int » et un « int.. ». Solution : pour savoir si cette valeur en fait partie, écris « (0..9).contains(x) » ou « x is 0..9 ».
    println(r == 0..5);
    println(r + r); //! « + » ne s'applique pas à un « int.. » et un « int.. ».
    println(r < r); //! « < » ne s'applique pas à un « int.. » et un « int.. ».
    println(r.contains("a")); //! Pour l'argument « n » de « contains », j'attendais un « int », et tu donnes un « string ».
    println(r["a"]); //! Pour l'indice, j'attendais un « int », et tu donnes un « string ».
    for (let i, x in r) { } //! Une suite se parcourt avec une seule variable.
    let pas = 0..5 by 0; //! Le pas d'une suite ne peut pas être 0. Pourquoi : elle n'avancerait jamais.
    let vide = 5..1; //! Cette suite ne contient rien. Solution : pour reculer, ajoute « by -1 ».
    0..5; //! Cette ligne ne fait rien.
}
