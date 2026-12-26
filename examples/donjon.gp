// Un héros traverse un donjon. Montre l'héritage : chaque monstre reprend ce que fait « Monstre », et n'écrit que
// ce qu'il a de particulier. « is » retrouve l'espèce de l'un d'eux, et chacun sert de clé dans un dictionnaire.

// « abstract » : un monstre est toujours d'une espèce précise, « Monstre("?", 1) » serait refusé.
abstract class Monstre {
    let nom: string;
    protected var vie: int;             // seuls les monstres s'en servent

    constructor(nom: string, vie: int) {
        this.nom = nom;
        this.vie = vie;
    }

    abstract method(int) frappe();      // chaque espèce doit écrire la sienne

    method(bool) debout() { return vie > 0; }
    method subit(degats: int) { vie = max(0, vie - degats); }
    method(string) cri() { return "${nom} grogne."; }
    method(string) toString() { return "${nom} (${vie} PV)"; }
}

class Gobelin extends Monstre {
    constructor(nom: string) { super(nom, 8); }
    override method(int) frappe() { return 2; }
}

// Un chef est un gobelin, avec quelque chose en plus. Il se crée comme lui : Chef("Grak").
class Chef extends Gobelin {
    override method(int) frappe() { return super.frappe() * 2; }
    override method(string) cri() { return "${super.cri()} Les autres reculent."; }
}

class Fantome extends Monstre {
    private var visible: bool = false;

    constructor() { super("Le fantôme", 6); }
    override method(int) frappe() { return 3; }

    // Un coup sur deux le traverse.
    override method subit(degats: int) {
        if (visible) { super.subit(degats); }
        visible = !visible;
    }
}

class Dragon extends Monstre {
    let tresor: int;
    private var souffle: int = 1;

    constructor(tresor: int) {
        super("Le dragon", 20);
        this.tresor = tresor;
    }

    override method(int) frappe() {
        souffle++;
        return if (souffle % 3 == 0) 9 else 4;
    }
    override method subit(degats: int) { super.subit(degats - 1); }     // ses écailles
}

class Heros {
    var vie: int = 60;
    var or: int = 0;
    let coups: int[Monstre] = [];       // combien il en a fallu contre chacun ; deux gobelins du même nom restent deux clés

    method(bool) combat(monstre: Monstre) {
        println("\n${monstre.cri()}");
        while (monstre.debout() && vie > 0) {
            coups[monstre] = coups.get(monstre, 0) + 1;
            monstre.subit(5);
            if (monstre.debout()) { vie -= monstre.frappe(); }
        }
        if (vie <= 0) { return false; }
        println("${monstre.nom} tombe en ${coups[monstre] ?? 0} coups. Il reste ${vie} PV au héros.");

        // Retrouver l'espèce, quand ce qui suit ne vaut que pour elle.
        if (monstre is Dragon(d)) { or += d.tresor; }
        if (monstre is Gobelin) { or += 5; }        // les chefs aussi
        return true;
    }
}

method main() {
    let donjon: Monstre[] = [Gobelin("Snik"), Chef("Grak"), Fantome(), Dragon(500)];
    println("Dans le donjon : ${donjon.map(m => string(m)).join(", ")}.");
    let heros = Heros { };
    for (let monstre in donjon) {
        if (!heros.combat(monstre)) {
            println("${monstre.nom} l'emporte. Fin de l'aventure.");
            return;
        }
    }
    println("\nLe héros ressort avec ${heros.or} pièces d'or.");
    donjon.sortBy(m => heros.coups.get(m, 0));
    println("Le plus coriace : ${donjon.last().nom}.");
}

test "un chef frappe deux fois plus fort qu'un gobelin" {
    check(Chef("a").frappe() == Gobelin("b").frappe() * 2);
}

test "un coup sur deux traverse le fantôme" {
    let f = Fantome();
    f.subit(5);
    check(string(f) == "Le fantôme (6 PV)");
    f.subit(5);
    check(string(f) == "Le fantôme (1 PV)");
}
