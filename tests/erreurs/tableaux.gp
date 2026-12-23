class P { var pv: int = 1; }

method f(t: P?[]) {}
method g(t: int[]) {}
method g(t: string[]) {}

method main() {
    let a = []; //! impossible de deviner le type des éléments
    let b = [1, "x"]; //! doivent avoir le même type : « int » et « string »
    let c: int[] = [1, 2.5]; //! élément de tableau : « int » attendu, « double » reçu
    let d: int[] = 5; //! « int[] » attendu, « int » reçu
    let e: int[] = null; //! « int[] » ne peut pas être null ; déclarez le type « int[]? »
    let p = [P {}];
    f(p); //! « P?[] » attendu, « P[] » reçu
    f([P {}, null]);
    p[0].pv = 2;
    p["0"]; //! indice : « int » attendu | aucun effet
    println(p[1.5].pv); //! indice : « int » attendu
    println(5[0]); //! s'applique aux tableaux, aux dictionnaires et aux chaînes, pas à « int »
    p.push(1); //! argument de « push » : « P » attendu
    p.push(); //! « push » attend 1 argument, 0 reçu
    p.pop(1); //! « pop » attend 0 argument, 1 reçu
    p.ajoute(1); //! « P[] » n'a pas de méthode « ajoute »
    println(p.push); //! est une méthode
    println(p.taille); //! « P[] » n'a pas de champ « taille »
    p.length = 0; //! n'est pas modifiable directement
}
