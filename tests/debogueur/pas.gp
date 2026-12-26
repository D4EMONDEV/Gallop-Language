// Avancer pas à pas : voir tests/debogueur.py, qui cite ces lignes par leur commentaire.
import paquet;

class Compte {
    let nom: string;
    var solde: int = 0;

    constructor(nom: string) {
        this.nom = nom;                         // constructeur
        solde = 1;
    }
    method verse(n: int) {
        if (n < 0) { return; }                  // début de verse
        solde += n;                             // versement
    }
    destructor() {
        println("fini ${nom}");                 // destructeur
    }
}

method(int) factorielle(n: int) {
    if (n <= 1) { return 1; }                   // début de factorielle
    let reste = factorielle(n - 1);             // rappel
    return n * reste;                           // fin de factorielle
}

method(T) premier<T>(t: T[]) {
    let x = t[0];                               // générique
    return x;
}

method applique(f: (int) => int) {
    println(f(4));                              // début d'applique
}

method jamais() {
    println("personne ne m'appelle");           // jamais
}

method referme() {
    let c = Compte("bref");                     // début de referme
    c.verse(1);                                 // fin de referme
}

method main() {
    let c = Compte("Zoé");                      // début
    c.verse(5);                                 // verse
    c.verse(-1);                                // verse rien
    let f = factorielle(4);                     // factorielle
    let t = [3, 1, 2];                          // tableau
    t.sortBy(x => 10 - x);                      // tri

    // rien ici
    var somme = 0;                              // somme
    for (let i in 1..4) {                       // boucle
        somme += i;                             // tour
    }
    let texte = match (somme) {                 // choix
        10 => { let s = "dix"; give s + "!"; }  // cas
        else => "autre";
    };
    println("${premier(t)} ${premier(["a"])}"); // deux versions
    let ajoute = (n: int) => {                  // fonction
        somme += n;                             // dans la fonction
    };
    ajoute(3);                                  // appel
    applique(x => x + 1);                       // applique
    referme();                                  // referme
    println("${f} ${somme} ${texte} ${deuxFois(4)}");     // paquet
}
