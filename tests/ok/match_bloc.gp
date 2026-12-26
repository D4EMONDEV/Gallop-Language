// Dans un « match » qui produit une valeur, un cas peut être un bloc : « give » donne alors la valeur du cas.
exception Oups { message: string; }
enum Bloc { Titre(texte: string), Liste(points: string[]), Trait }
struct Point { x: int; y: int; nom: string; }

class Objet {
    let nom: string;
    constructor(nom: string) { this.nom = nom; }
    destructor() { println("fin de ${nom}"); }
}

method(string) html(b: Bloc) {
    return match (b) {
        Titre(t) => "<h1>${t}</h1>";
        Liste(points) => {
            var lignes = "";
            for (let p in points) { lignes += "<li>${p}</li>"; }
            give "<ul>${lignes}</ul>";
        }
        Trait => "<hr>";
    };
}

// Chaque façon de quitter un bloc.
method(string) sortie(n: int) {
    let s = match (n) {
        0 => { return "parti"; }
        1 => {
            for (let i in 0..<10) { if (i == 3) { give "trois"; } }
            give "jamais";
        }
        2 => {
            try { give Objet("dedans").nom + "!"; } finally { println("finally"); }
        }
        3 => {
            try { throw Oups { message: "oh" }; } catch (e: Oups) { give e.message; }
        }
        4 => {      // le « finally » lance une erreur : la valeur donnée est oubliée, et rendue
            try {
                try { give "oubliée ${n}"; } finally { if (n == 4) { throw Oups { message: "à la place" }; } }
            } catch (e: Oups) { println("attrapé : ${e.message}"); }
            give "une autre ${n}";
        }
        5 => { throw Oups { message: "lancé d'un cas" }; }
        else => { let o = Objet("autre"); give o.nom; }
    };
    return "[${s}]";
}

method(int) lu(a: int, b: int, c: int) { return a * 100 + b * 10 + c; }
method(string) lu(a: string, b: string, c: string) { return "${a} ${b} ${c}"; }
method(string) lu(a: Point, b: Point) { return "${a.nom}${a.x} ${b.nom}${b.x}"; }

// Un bloc change une variable que le reste de l'expression a déjà lue : la première lecture n'en sait rien.
method changer() {
    var x = 1;
    println(lu(x, match (x) { 1 => { x = 5; give 2; } else => 3; }, x));
    var t = "avant" + "${x}";
    println(lu(t, match (x) { 5 => { t = "après" + "${x}"; give "puis"; } else => ""; }, t));
    var p = Point { x: 1, y: 2, nom: "p" + "${x}" };
    println(lu(p, match (x) { 5 => { p.nom = "q"; p.x = 9; give p; } else => p; }));
    var o = Objet("premier");
    println(lu(o.nom, match (x) { 5 => { o = Objet("second"); give o.nom; } else => ""; }, o.nom));
    var c = [1, 2, 3];
    println(c + match (x) { 5 => { c = [4]; give c; } else => [0]; } + c);
}

class Compte {
    let numéro: int;
    let nom: string;
    var essais: int = 0;
    constructor(n: int) {
        nom = match (n % 2) {
            0 => { numéro = n; give "pair"; }
            else => { numéro = -n; essais++; give "impair"; }
        };
    }
}

method(int) give(n: int) { return n + 1; }

// Un bloc dans une fonction x => valeur, dans une valeur par défaut, dans un autre bloc.
method ailleurs() {
    println([1, 2, 3].map(n => match (n) { 2 => { var s = 0; for (let i in 0..n) { s += i; } give s; } else => n; }));
    let c = Compte(3);
    println("${c.nom} ${c.numéro} ${c.essais} ${Compte(4).nom}");
    let d = match (c.essais) {
        1 => {
            let dedans = match (c.nom) { "impair" => { give "i" + "!"; } else => { give "p"; } };
            if (dedans.length == 2) { give [dedans]; }
            give [];
        }
        else => ["non"];
    };
    println(d);
    var a: string? = null;
    let n = match (d.length) { 1 => { a = "su"; give 1.5; } else => { a = "aussi"; give 2; } };
    println("${n} ${a.length}");
    let vide: int? = match (n > 1) { true => { give null; } else => 3; };
    println(vide ?? -1);
    // « give » reste un nom comme un autre.
    let give = 3;
    println(give + 1);
    println(match (give) { 3 => { give (give(give) + 1); } else => 0; });
}

method main() {
    for (let b in [Bloc.Titre("un"), Bloc.Liste(["a", "b"]), Bloc.Trait]) { println(html(b)); }
    for (let i in 0..6) {
        try { println(sortie(i)); } catch (e: Oups) { println("erreur : ${e.message}"); }
    }
    changer();
    ailleurs();
    for (let i in 0..5) {
        let v = "a${i}" + match (i % 3) {
            0 => { continue; }
            1 => {
                if (i > 3) { break; }
                give "un";
            }
            else => { give "deux"; }
        };
        println(v);
    }
}
