// Les chemins que suit le programme quand une erreur l'interrompt n'importe où dans un « try ».
exception Autre { }
method(int) derniers() {
    while (true) {
        try { println("a"); } finally { return 1; } //! « return » est interdit dans « finally ». Pourquoi : il ferait oublier l'erreur en cours.
        try { println("a"); } finally { break; } //! Ce code ne sera jamais exécuté. | « break » ne peut pas sortir de « finally ». Pourquoi : il ferait oublier l'erreur en cours.
        try { println("a"); } finally { continue; } //! « continue » ne peut pas sortir de « finally ». Pourquoi : il ferait oublier l'erreur en cours.
        try { println("a"); } finally { while (true) { break; } }
    }
}

method(int) sansRetour(n: int) {
    try { if (n > 1) { return 1; } throw Autre { }; } catch (e: Autre) { println("a"); }
} //! « sansRetour » peut se terminer sans renvoyer de « int ». Solution : ajoute un « return » sur ce chemin.

method(int) bon(n: int) {
    try { return 1; } catch (e) { return 2; }
}
method(int) bon2(n: int) {
    try { println("a"); } finally { throw Autre { }; }
}

method inaccessible() {
    throw Autre { };
    println("jamais"); //! Ce code ne sera jamais exécuté.
}

method oubli(p: string?) {
    var q = p;
    if (q != null) {
        try { q = null; q = "a"; } catch (e) { println(q.length); } //! « q », de type « string? », est peut-être null. Solution : teste-le d'abord avec « != null », ou utilise « ?. », « ?? » ou « ! ».
        println(q.length); //! « q », de type « string? », est peut-être null. Solution : teste-le d'abord avec « != null », ou utilise « ?. », « ?? » ou « ! ».
    }
}
class Champ {
    let a: int;
    let b: int;
    constructor() {
        try { a = 1; } catch (e) { a = 2; } //! « a » a peut-être déjà reçu une valeur. Pourquoi : il est déclaré avec « let », et n'en reçoit qu'une.
        try { println("x"); } finally { b = 1; }
    }
}
class Champ2 {
    let a: int;
    constructor() {
        try { a = 1; } catch (e) { }
    } //! Ce constructeur peut se terminer sans donner de valeur à : a.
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
        e.plus(); //! « plus » modifie la struct, mais « e » est l'erreur attrapée : tu ne peux pas la changer. Solution : copie-la dans une « var ».
        var copie = e;
        copie.plus();
    }
}

// Dans un « finally », une variable affectée par le corps a pu l'être ou non.
method finalement(p: string?) {
    var q = p;
    if (q == null) { return; }
    try { q = null; } finally { println(q.length); } //! « q », de type « string? », est peut-être null. Solution : teste-le d'abord avec « != null », ou utilise « ?. », « ?? » ou « ! ».
    q = p;
    if (q == null) { return; }
    try { println("a"); } finally { println(q.length); }
    println(q.length);
    try { println("a"); } finally { q = null; }
    println(q.length); //! « q », de type « string? », est peut-être null. Solution : teste-le d'abord avec « != null », ou utilise « ?. », « ?? » ou « ! ».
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
        println(q.length); //! « q », de type « string? », est peut-être null. Solution : teste-le d'abord avec « != null », ou utilise « ?. », « ?? » ou « ! ».
        println(r.length); //! « r », de type « string? », est peut-être null. Solution : teste-le d'abord avec « != null », ou utilise « ?. », « ?? » ou « ! ».
        println(s.length); //! « s », de type « string? », est peut-être null. Solution : teste-le d'abord avec « != null », ou utilise « ?. », « ?? » ou « ! ».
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
} //! « unSeul » peut se terminer sans renvoyer de « int ». Solution : ajoute un « return » sur ce chemin.

class Boucle {
    let a: int;
    constructor() {
        while (true) { try { a = 1; } catch (e) { break; } } //! Tu ne peux pas donner sa valeur à « a » dans une boucle. Pourquoi : il est déclaré avec « let », et n'en reçoit qu'une.
    } //! Ce constructeur peut se terminer sans donner de valeur à : a.
}

method main() { }
