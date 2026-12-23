class J { let nom: string; let agit: () => int = () => 1; }
method(int) seule() { return 1; }

method appels(j: J?) {
    println(seule); //! « seule » est une méthode : pour l'appeler, écrivez seule()
    println(seule + 1); //! « + » ne s'applique pas à « () => int » et « int » ; « seule » est une méthode
    seule; //! cette expression n'a aucun effet ; « seule » est une méthode
    let f = (x: int) => x;
    f("a"); //! argument de la fonction : « int » attendu, « string » reçu
    f(1, 2); //! cette fonction de type « (int) => int » attend 1 argument, 2 reçus
    f.nom; //! « (int) => int » n'a pas de champs
    3(4); //! une valeur de type « int » n'est pas une fonction
    let s = "a";
    s(3); //! « s » est une variable, pas une méthode
    let t: ((int) => int)? = null;
    t(3); //! cette valeur de type « ((int) => int)? » peut être null
    j.agit(); //! cette valeur de type « J? » peut être null
    (x => x)(3); //! impossible de deviner le type des paramètres
    let fact = (n: int) => fact(n - 1); //! « fact » n'existe pas encore dans sa propre valeur ; une fonction qui s'appelle elle-même
    let g = println; //! « println » n'est pas une valeur ; écrivez x => println(x)
    let a = f == f; //! « == » ne s'applique pas à « (int) => int » et « (int) => int »
    let z = z; //! « z » n'existe pas encore dans sa propre valeur
    f(1) = 2; //! affectation dans une copie temporaire
}

method main() {}

method deux(h: () => void) { h(); }
method deux(h: (int) => void) { h(1); }
method(int) un() { return 1; }
method cascade() {
    deux(() => 1); //! aucune surcharge de « deux » n'accepte (() => int)
    deux(() => un());
    let g = inconnue; //! nom inconnu « inconnue »
    g(); // déjà signalé
}
