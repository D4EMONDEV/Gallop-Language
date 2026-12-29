// « give » donne la valeur d'un cas : ce qui manque, ce qui est de trop, et ce que l'on ne sait plus après.
method(int) unCas(n: int) {
    let a = match (n) {
        1 => { println("x"); } //! Ce cas peut finir sans donner de valeur. Solution : termine ce chemin par « give valeur; ».
        2 => {
            for (let i in 0..<n) { give i; }
        } //! Ce cas peut finir sans donner de valeur. Solution : termine ce chemin par « give valeur; ».
        3 => {
            n + 1; //! Cette ligne ne fait rien. Solution : pour que le cas donne cette valeur, écris « give ...; ».
            give 3;
        }
        else => { give 4; println("après"); } //! Ce code ne sera jamais exécuté.
    };
    let b = match (n) { 1 => { return 1; } else => { return 2; } }; //! Aucun cas de ce « match » ne donne de valeur : ils s'en vont tous.
    return a;
}

method ailleurs(n: int) {
    give 3; //! « give » ne sert qu'à donner la valeur d'un cas de « match ». Solution : écris « let x = match (y) { 1 => { ... give 3; } ... } ».
    match (n) { 1 => { give n; } else => {} } //! « give » ne sert qu'à donner la valeur d'un cas de « match ». Solution : écris « let x = match (y) { 1 => { ... give 3; } ... } ».
    let a = match (n) {
        1 => {
            let f = [1].map(x => { give x; }); //! « give » ne sert qu'à donner la valeur d'un cas de « match ». Solution : écris « let x = match (y) { 1 => { ... give 3; } ... } » ; une fonction « x => { ... } » renvoie la sienne avec « return ».
            give 1;
        }
        else => {
            try { println("a"); } finally { give 2; } //! « give » ne peut pas sortir de « finally ». Pourquoi : il ferait oublier l'erreur en cours.
        }
    };
    let b = match (n) { 1 => { give 1; } else => { give "a"; } }; //! Les cas d'un « match » doivent avoir le même type, et tu mélanges « int » et « string ».
    let c: string = match (n) { 1 => { give 1; } else => { give 2; } }; //! Pour la variable « c », j'attendais un « string », et tu donnes un « int ». Solution : utilise « string(...) » ou « "${...}" ».
}

method oublis(n: int) {
    var a: string? = null;
    a = "x";
    let b = match (n) { 1 => { a = null; give 1; } else => 2; };
    println(a.length); //! « a », de type « string? », est peut-être null. Solution : teste-le d'abord avec « != null », ou utilise « ?. », « ?? » ou « ! ».
    a = "y";
    for (let i in 0..2) {
        println(a.length); //! « a », de type « string? », est peut-être null. Solution : teste-le d'abord avec « != null », ou utilise « ?. », « ?? » ou « ! ».
        println(match (i) { 1 => { a = null; give 1; } else => 2; });
    }
    a = "z";
    let c = match (n) { 1 => { try { give 1; } finally { a = null; } } else => 2; };
    println(a.length); //! « a », de type « string? », est peut-être null. Solution : teste-le d'abord avec « != null », ou utilise « ?. », « ?? » ou « ! ».
    a = if (n > 3) "u" else null;
    if (a != null && match (n) { 5 => { a = null; give true; } else => true; }) { println(a.length); } //! « a », de type « string? », est peut-être null. Solution : teste-le d'abord avec « != null », ou utilise « ?. », « ?? » ou « ! ».
    a = "v";
    let d = n > 3 && match (n) { 5 => { a = null; give true; } else => true; };
    println("${d} ${a.length}"); //! « a », de type « string? », est peut-être null. Solution : teste-le d'abord avec « != null », ou utilise « ?. », « ?? » ou « ! ».
}

class Compte {
    let x: int;
    let y: int;
    constructor(n: int) {
        y = match (n) { 1 => { x = 3; give 2; } else => 5; };
    } //! Ce constructeur peut se terminer sans donner de valeur à : x.
    constructor(n: int, m: int) {
        y = match (n) { 1 => { x = 3; give 2; } else => 5; };
        x = 4; //! « x » a peut-être déjà reçu une valeur. Pourquoi : il est déclaré avec « let », et n'en reçoit qu'une.
    }
}

method main() { println(unCas(1)); ailleurs(1); oublis(1); println(Compte(1).x + Compte(1, 2).x); }
