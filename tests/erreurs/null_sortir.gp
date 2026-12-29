// « ?? return », « ?? throw », « ?? continue » et « ?? break » : là où ils ne conviennent pas.
exception Rate { }

let X = "a".toInt() ?? return 3;                //! Une constante ne peut pas utiliser « ?? ». Pourquoi : elle est calculée avant de lancer le programme.

class Champs {
    let y: int = "3".toInt() ?? throw Rate { };
    let x: int = "3".toInt() ?? return 3;       //! « return » ne s'écrit que dans une méthode.
}

class Demi {
    let nom: string;
    constructor(n: string?) { nom = n ?? return; }              //! Ce constructeur peut se terminer sans donner de valeur à : nom.
}

class Entier {
    let nom: string;
    constructor(n: string?) { nom = "a"; let k = n ?? return; println(k); }
}

method(int) renvoie(a: int?) { return a ?? return "b"; }        //! Pour la valeur renvoyée, j'attendais un « int », et tu donnes un « string ».
method(int) sansValeur(a: int?) { return a ?? return; }         //! « sansValeur » doit renvoyer un « int ». Solution : écris « return valeur; ».
method deTrop(a: int?) { println(a ?? return 3); }              //! « deTrop » ne dit pas qu'elle renvoie une valeur. Solution : écris « method(TYPE) deTrop(...) ».

// Après « texte ?? return », texte n'est plus null.
method suite(texte: string?, autre: string?) {
    let t = texte ?? return;
    println(t.length + texte.length);
    autre ?? return;
    println(autre.length);
}

method essaie(a: int?) {
    while ((a ?? break) > 2) { println("!"); }                 //! « break » ne s'écrit pas dans l'en-tête d'une boucle. Solution : écris ce test dans son corps.
    for (var i = 0; i < 3; i += (a ?? continue)) { }            //! « continue » ne s'écrit pas dans l'en-tête d'une boucle. Solution : écris ce test dans son corps.
    let n = a ?? break;                                         //! « break » ne s'écrit que dans une boucle.
    for (let i in 0..<(a ?? continue)) { println(i + n); }      //! « continue » ne s'écrit que dans une boucle.
    for (let i in 1..3) { for (let j in 0..<(a ?? continue)) { println(i + j); } }
    println(["1"].map(s => s.toInt() ?? return 0));             //! « return » ne s'écrit que dans une fonction à accolades. Solution : écris « x => { ... } ».
    let g = (s: string) => s.toInt() ?? return 0;               //! « return » ne s'écrit que dans une fonction à accolades. Solution : écris « x => { ... } ».
    for (let i in 1..3) { let h = (s: string) => s.toInt() ?? break; println(h("3") + g("3") + i); }    //! « break » ne s'écrit que dans une boucle.
    for (let i in 1..3) { while ((a ?? break) > i) { println("!"); } }  //! « break » ne s'écrit pas dans l'en-tête d'une boucle. Solution : écris ce test dans son corps.
    let b: string = a ?? return;                                //! Pour la variable « b », j'attendais un « string », et tu donnes un « int ». Solution : utilise « string(...) » ou « "${...}" ».
    try { println(b); } finally { println(a ?? return); }       //! « return » est interdit dans « finally ». Pourquoi : il ferait oublier l'erreur en cours.
}

method main() {
    let x = 3 + 4 ?? return;                                    //! « + » se calcule avant « ?? ». Solution : ajoute des parenthèses, « a + (b ?? c) ».
    println(x);
    3 ?? return;                                                //! « ?? » ne sert à rien ici : « int » n'est jamais null.
}
