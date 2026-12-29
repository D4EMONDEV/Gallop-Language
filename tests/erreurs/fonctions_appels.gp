class J { let nom: string; let agit: () => int = () => 1; }
method(int) seule() { return 1; }

method appels(j: J?) {
    println(seule); //! Je ne sais pas afficher un « () => int ». Solution : « seule » est une méthode ; pour l'appeler, écris « seule() ».
    println(seule + 1); //! « + » ne s'applique pas à un « () => int » et un « int ». Solution : « seule » est une méthode ; pour l'appeler, écris « seule() ».
    seule; //! Cette ligne ne fait rien. Solution : « seule » est une méthode ; pour l'appeler, écris « seule() ».
    let f = (x: int) => x;
    f("a"); //! Pour l'argument de la fonction, j'attendais un « int », et tu donnes un « string ».
    f(1, 2); //! Cette fonction de type « (int) => int » attend 1 argument, et tu en donnes 2.
    f.nom; //! « (int) => int » n'a pas de champs.
    3(4); //! Cette valeur de type « int » n'est pas une fonction : on ne peut pas l'appeler.
    let s = "a";
    s(3); //! « s » est une variable, pas une méthode.
    let t: ((int) => int)? = null;
    t(3); //! « t », de type « ((int) => int)? », est peut-être null. Solution : teste-le d'abord avec « != null », ou utilise « ?? » ou « ! ».
    j.agit(); //! Cette valeur, de type « J? », est peut-être null. Solution : teste-la d'abord avec « != null », ou utilise « ?. », « ?? » ou « ! ».
    (x => x)(3); //! Je n'arrive pas à deviner le type des paramètres. Solution : écris « (x: type) => ... ».
    let fact = (n: int) => fact(n - 1); //! « fact » n'existe pas encore dans sa propre valeur. Solution : une fonction qui s'appelle elle-même s'écrit avec « method ».
    let g = println; //! « println » n'est pas une valeur. Solution : écris « x => println(x) ».
    let a = f == f; //! « == » ne s'applique pas à un « (int) => int » et un « (int) => int ».
    let z = z; //! « z » n'existe pas encore dans sa propre valeur.
    f(1) = 2; //! Tu changes ici une copie, qui disparaît aussitôt. Solution : range d'abord le résultat dans une « var ».
}

method main() {}

method deux(h: () => void) { h(); }
method deux(h: (int) => void) { h(1); }
method(int) un() { return 1; }
method cascade() {
    deux(() => 1); //! Aucune méthode « deux » n'accepte (() => int).
    deux(() => un());
    let g = inconnue; //! Je ne connais pas le nom « inconnue ».
    g(); // déjà signalé
}
