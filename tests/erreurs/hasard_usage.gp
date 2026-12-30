// shuffle mélange le tableau lui-même, pick en choisit un élément.
method f(t: int[], fixe: int[3], d: int[string]) {
    println(t.random()); //! « int[] » n'a pas de méthode « random ». Solution : utilise « pick() ».
    fixe.shuffle(); //! « shuffle » modifie le tableau, mais « fixe » est un paramètre : tu ne peux pas le changer. Solution : copie-le dans une « var ».
    println(fixe.pick());
    t.shuffle(3); //! « shuffle » attend 0 argument, et tu en donnes 1.
    println(t.pick(2)); //! « pick » attend 0 argument, et tu en donnes 1.
    let x = t.shuffle(); //! Cet appel ne renvoie aucune valeur. Pourquoi : « shuffle » mélange le tableau lui-même, au lieu d'en donner un autre. Solution : écris d'abord « t.shuffle(); », puis sers-toi de « t ».
    println(d.pick()); //! « int[string] » n'a pas de méthode « pick ».
    println("abc".pick()); //! « string » n'a pas de méthode « pick ».
    seedRandom(); //! « seedRandom » attend 1 argument, et tu n'en donnes pas. Solution : écris « seedRandom(nombre) ».
    seedRandom(1.5); //! Pour le nombre de « seedRandom », j'attendais un « int », et tu donnes un « double ». Solution : convertis-le avec « int(...) ».
    seedRandom("a"); //! Pour le nombre de « seedRandom », j'attendais un « int », et tu donnes un « string ».
    println(seedRandom(1)); //! Cet appel ne renvoie aucune valeur.
    let g = random; //! « random » n'est pas une valeur. Solution : écris « () => random(1..6) ».
    let h = seedRandom; //! « seedRandom » n'est pas une valeur. Solution : écris « x => seedRandom(x) ».
    let random = (n: int) => n + 1;
    println(random(3));
    println(random(1..3)); //! Cette fonction n'attend pas une suite.
}
