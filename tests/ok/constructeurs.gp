struct Vector2 { x: float; y: float; }
struct Badge { texte: string; }

method(int) trace(nom: string, v: int) {
    printf("${nom} ");
    return v;
}

class Player {
    let name: string;
    var health: int;
    var position: Vector2 = Vector2 { x: 1.0, y: 2.0 };
    var badge: Badge;
    var rival: Player?;

    constructor(name: string, level: int) {
        this.name = name + "!";
        health = 100 + level * 10;
        badge = Badge { texte: "niveau " + "${level}" };
        position.x += 0.5;
    }

    // Surcharge.
    constructor(name: string) {
        this.name = name;
        badge = Badge { texte: name };
        badge = Badge { texte: badge.texte + "?" };
        if (name.length > 5) {
            health = 1;
            return;
        } else {
            health = 2;
        }
        health = health + 1;
    }

    method(string) decrit() {
        return "${name} ${health} ${position.x} ${badge.texte}";
    }
}

// Valeurs par défaut évaluées après les arguments, avant le corps.
class Ordre {
    var a: int = trace("defaut-a", 1);
    var b: int;
    var c: int = trace("defaut-c", 3);

    constructor(b: int) {
        this.b = trace("corps", b);
    }
}

class Registre {
    var dernier: Noeud?;
    var total: int = 0;

    method inscrit(n: Noeud) {
        dernier = n;
        total++;
    }
}

// « this » peut servir dès que l'objet est complet.
class Noeud {
    let id: int;
    let parent: Noeud?;
    weak var registre: Registre?;
    var enfant: Noeud?;

    constructor(id: int, parent: Noeud?, r: Registre) {
        this.id = id;
        this.parent = parent;
        registre = r;
        r.inscrit(this);
        annonce();
    }

    method annonce() {
        printf("[${id}] ");
    }
}

class Compte {
    let signe: string;
    var somme: int;

    constructor(n: int) {
        if (n < 0) {
            signe = "negatif";
        } else if (n == 0) {
            signe = "nul";
        } else {
            signe = "positif";
        }
        somme = 0;
        for (var i = 1; i <= n; i++) {
            somme += i;
        }
    }
}

class Vide {
    constructor() {}
}

// Un constructeur peut servir de valeur par défaut, et une classe sans
// constructeur garde les accolades.
class Equipe {
    var chef: Player = Player("Chef");
    let vide: Vide = Vide();
    weak var fantome: Player? = Player("Ombre");
}

method(Player) recrute(nom: string) {
    return Player(nom, 1);
}

method main() {
    let hero = Player("Epona", 5);
    println(hero.decrit());
    println(Player("Jolly").decrit());
    println(Player("Bucephale").decrit());
    println(recrute("Rapide").name);
    hero.rival = Player("Rival");
    println("${hero.rival!.name} ${Player("x", 0).rival == null}");

    let o = Ordre(trace("argument", 2));
    println("${o.a}${o.b}${o.c}");

    let r = Registre {};
    let racine = Noeud(1, null, r);
    let fils = Noeud(2, racine, r);
    println("${r.total} ${r.dernier! == fils} ${fils.parent!.id} ${fils.registre == r}");

    println("${Compte(-5).signe} ${Compte(0).signe} ${Compte(4).signe} ${Compte(4).somme}");
    let e = Equipe {};
    println("${e.chef.name} ${e.fantome == null}");
}
