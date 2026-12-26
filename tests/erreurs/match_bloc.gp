// « give » donne la valeur d'un cas : ce qui manque, ce qui est de trop, et ce que l'on ne sait plus après.
method(int) unCas(n: int) {
    let a = match (n) {
        1 => { println("x"); } //! ce cas peut finir sans donner de valeur ; terminez ce chemin par « give valeur; »
        2 => {
            for (let i in 0..<n) { give i; }
        } //! ce cas peut finir sans donner de valeur
        3 => {
            n + 1; //! cette expression n'a aucun effet ; pour donner cette valeur au cas : give ...;
            give 3;
        }
        else => { give 4; println("après"); } //! ce code ne sera jamais exécuté
    };
    let b = match (n) { 1 => { return 1; } else => { return 2; } }; //! aucun cas de ce « match » ne donne de valeur : ils s'en vont tous
    return a;
}

method ailleurs(n: int) {
    give 3; //! « give » donne sa valeur à un cas de « match » qui en produit une
    match (n) { 1 => { give n; } else => {} } //! « give » donne sa valeur à un cas de « match » qui en produit une
    let a = match (n) {
        1 => {
            let f = [1].map(x => { give x; }); //! une fonction x => { ... } renvoie la sienne avec « return »
            give 1;
        }
        else => {
            try { println("a"); } finally { give 2; } //! « give » ne peut pas sortir de « finally »
        }
    };
    let b = match (n) { 1 => { give 1; } else => { give "a"; } }; //! les cas d'un « match » doivent avoir le même type : « int » et « string »
    let c: string = match (n) { 1 => { give 1; } else => { give 2; } }; //! « string » attendu, « int » reçu
}

method oublis(n: int) {
    var a: string? = null;
    a = "x";
    let b = match (n) { 1 => { a = null; give 1; } else => 2; };
    println(a.length); //! peut être null
    a = "y";
    for (let i in 0..2) {
        println(a.length); //! peut être null
        println(match (i) { 1 => { a = null; give 1; } else => 2; });
    }
    a = "z";
    let c = match (n) { 1 => { try { give 1; } finally { a = null; } } else => 2; };
    println(a.length); //! peut être null
    a = if (n > 3) "u" else null;
    if (a != null && match (n) { 5 => { a = null; give true; } else => true; }) { println(a.length); } //! peut être null
    a = "v";
    let d = n > 3 && match (n) { 5 => { a = null; give true; } else => true; };
    println("${d} ${a.length}"); //! peut être null
}

class Compte {
    let x: int;
    let y: int;
    constructor(n: int) {
        y = match (n) { 1 => { x = 3; give 2; } else => 5; };
    } //! le constructeur peut se terminer sans donner de valeur à : x
    constructor(n: int, m: int) {
        y = match (n) { 1 => { x = 3; give 2; } else => 5; };
        x = 4; //! le champ « x », déclaré avec « let », a peut-être déjà reçu une valeur
    }
}

method main() { println(unCas(1)); ailleurs(1); oublis(1); println(Compte(1).x + Compte(1, 2).x); }
