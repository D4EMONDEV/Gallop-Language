// Les chemins que suit le programme quand une erreur l'interrompt n'importe où dans un « try ».
exception Autre { }
method(int) derniers() {
    while (true) {
        try { println("a"); } finally { return 1; } //! « return » est interdit dans « finally » : il ferait oublier l'erreur en cours
        try { println("a"); } finally { break; } //! ce code ne sera jamais exécuté | « break » ne peut pas sortir de « finally » : il ferait oublier l'erreur en cours
        try { println("a"); } finally { continue; } //! « continue » ne peut pas sortir de « finally » : il ferait oublier l'erreur en cours
        try { println("a"); } finally { while (true) { break; } }
    }
}

method(int) sansRetour(n: int) {
    try { if (n > 1) { return 1; } throw Autre { }; } catch (e: Autre) { println("a"); }
} //! « sansRetour » peut se terminer sans renvoyer de valeur de type « int »

method(int) bon(n: int) {
    try { return 1; } catch (e) { return 2; }
}
method(int) bon2(n: int) {
    try { println("a"); } finally { throw Autre { }; }
}

method inaccessible() {
    throw Autre { };
    println("jamais"); //! ce code ne sera jamais exécuté
}

method oubli(p: string?) {
    var q = p;
    if (q != null) {
        try { q = null; q = "a"; } catch (e) { println(q.length); } //! cette valeur de type « string? » peut être null ; testez-la avec « != null », ou utilisez « ?. », « ?? » ou « ! »
        println(q.length); //! cette valeur de type « string? » peut être null ; testez-la avec « != null », ou utilisez « ?. », « ?? » ou « ! »
    }
}
class Champ {
    let a: int;
    let b: int;
    constructor() {
        try { a = 1; } catch (e) { a = 2; } //! le champ « a », déclaré avec « let », a peut-être déjà reçu une valeur
        try { println("x"); } finally { b = 1; }
    }
}
class Champ2 {
    let a: int;
    constructor() {
        try { a = 1; } catch (e) { }
    } //! le constructeur peut se terminer sans donner de valeur à : a
}
class Champ3 {
    let a: int;
    constructor() {
        try { println(1); } finally { a = 1; }
        println(a);
    }
}

struct Compteur { n: int = 0; method plus() { n += 1; } }
exception Pleine { n: int = 0; method plus() { n += 1; } }

method modifier() {
    try { println("a"); } catch (e: Pleine) {
        e.plus(); //! « plus » modifie la struct, mais l'erreur attrapée « e » n'est pas modifiable ; copiez-la dans une « var »
        var copie = e;
        copie.plus();
    }
}

// Dans un « finally », une variable affectée par le corps a pu l'être ou non.
method finalement(p: string?) {
    var q = p;
    if (q == null) { return; }
    try { q = null; } finally { println(q.length); } //! cette valeur de type « string? » peut être null ; testez-la avec « != null », ou utilisez « ?. », « ?? » ou « ! »
    q = p;
    if (q == null) { return; }
    try { println("a"); } finally { println(q.length); }
    println(q.length);
    try { println("a"); } finally { q = null; }
    println(q.length); //! cette valeur de type « string? » peut être null ; testez-la avec « != null », ou utilisez « ?. », « ?? » ou « ! »
    try { q = "b"; } finally { println("c"); }
    println(q.length);
}

// Au deuxième tour, ce que le « try » du premier a fait compte aussi.
method tours(p: string?) {
    var q = p;
    var r = p;
    var s = p;
    if (q == null || r == null || s == null) { return; }
    for (let i in 1..2) {
        println(q.length); //! cette valeur de type « string? » peut être null ; testez-la avec « != null », ou utilisez « ?. », « ?? » ou « ! »
        println(r.length); //! cette valeur de type « string? » peut être null ; testez-la avec « != null », ou utilisez « ?. », « ?? » ou « ! »
        println(s.length); //! cette valeur de type « string? » peut être null ; testez-la avec « != null », ou utilisez « ?. », « ?? » ou « ! »
        try { q = null; } catch (e) { r = null; } finally { s = null; }
    }
}

// Un « throw » arrête le chemin : ensuite, la variable n'est pas null.
method(int) sinonLancer(p: string?) {
    if (p == null) { throw Autre { }; }
    return p.length;
}

method(int) toujours() {
    try { throw Autre { }; } finally { println("a"); }
}
method(int) unSeul(n: int) {
    try { if (n > 0) { throw Autre { }; } else { return 1; } } catch (e) { println("a"); }
} //! « unSeul » peut se terminer sans renvoyer de valeur de type « int »

class Boucle {
    let a: int;
    constructor() {
        while (true) { try { a = 1; } catch (e) { break; } } //! le champ « a », déclaré avec « let », ne peut pas être affecté dans une boucle
    } //! le constructeur peut se terminer sans donner de valeur à : a
}

method main() { }
