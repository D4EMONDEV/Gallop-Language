// shuffle mélange le tableau lui-même, pick en choisit un élément.
method f(t: int[], fixe: int[3], d: int[string]) {
    println(t.random()); //! « int[] » n'a pas de méthode « random » ; utilisez pick()
    fixe.shuffle(); //! « shuffle » modifie le tableau, mais le paramètre « fixe » n'est pas modifiable ; copiez-le dans une « var »
    println(fixe.pick());
    t.shuffle(3); //! « shuffle » attend 0 argument, 1 reçu
    println(t.pick(2)); //! « pick » attend 0 argument, 1 reçu
    let x = t.shuffle(); //! cet appel ne renvoie aucune valeur
    println(d.pick()); //! « int[string] » n'a pas de méthode « pick »
    println("abc".pick()); //! « string » n'a pas de méthode « pick »
    seedRandom(); //! « seedRandom » attend 1 argument, 0 reçu : seedRandom(nombre)
    seedRandom(1.5); //! nombre de « seedRandom » : « int » attendu, « double » reçu
    seedRandom("a"); //! nombre de « seedRandom » : « int » attendu, « string » reçu
    println(seedRandom(1)); //! ne renvoie
    let g = random; //! « random » n'est pas une valeur ; écrivez () => random(1..6)
    let h = seedRandom; //! « seedRandom » n'est pas une valeur ; écrivez x => seedRandom(x)
    let random = (n: int) => n + 1;
    println(random(3));
    println(random(1..3)); //! une suite s'écrit directement dans « for (let i in 1..10) », « random(1..10) », « t.pushAll(1..10) » ou un cas de « match »
}
