// exit(code) arrête le programme de n'importe où, sans lancer les destructeurs.
class Fichier {
    let nom: string;
    static var ouverts: int = 0;
    destructor() { println("range ${nom}"); }
}

// Rien ne suit exit : pas besoin de return, et `texte` n'est plus null après le if.
method(string) lire(chemin: string) {
    let f = Fichier { nom: chemin };
    let texte = readFile(chemin);
    if (texte == null) {
        eprintf("introuvable : ${f.nom}");
        exit(3);
    }
    return texte;
}

method(int) choix(n: int) {
    match (n) {
        1 => return 5;
        2 => exit(4);
        else => { exit(-1); }
    }
}

method(string) nom(x: int?) {
    if (x == null) { exit(5); } else { return "n${x}"; }
}

method main() {
    { let court = Fichier { nom: "un bloc fini" }; }
    let f = (x: int) => { if (x > 0) { return x * 2; } exit(6); };
    println("${f(4)} ${choix(1)} ${nom(7)}");
    let garde = Fichier { nom: "jamais affiché" };
    while (true) {
        printf("pas de fin de ligne");
        println(lire("/absent/fichier").length);
    }
}
