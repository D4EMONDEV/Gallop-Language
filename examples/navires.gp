// Une bataille navale contre l'ordinateur, qui ne tire pas : combien de coups vous faut-il ?
//
//   gallop run examples/navires.gp
//
// Les règles sont dans navires/regles.txt. « inside » les emporte dans l'exécutable : « gallop build » donne un seul fichier.
let TAILLE = 6;

class Mer {
    private let navires: bool[] = [false; TAILLE * TAILLE].copy();
    private let vises: bool[] = [false; TAILLE * TAILLE].copy();

    constructor() { for (let n in [3, 3, 2]) { cache(n); } }

    private method cache(longueur: int) {
        while (true) {
            let pas = if (random(1..2) == 1) 1 else TAILLE;         // couché ou debout
            let long = random(0..TAILLE - longueur);
            let large = random(0..<TAILLE);
            let debut = if (pas == 1) large * TAILLE + long else long * TAILLE + large;
            let cases: int[] = [];
            for (let i in 0..<longueur) { cases.push(debut + i * pas); }
            if (cases.any(c => navires[c])) { continue; }           // un autre y est déjà
            for (let c in cases) { navires[c] = true; }
            return;
        }
    }

    method(bool) estDejaVise(place: int) { return vises[place]; }

    // Vrai si un navire est touché.
    method(bool) tire(place: int) { vises[place] = true; return navires[place]; }

    method(int) reste() {
        var n = 0;
        for (let i, navire in navires) { if (navire && !vises[i]) { n++; } }
        return n;
    }

    method montre() {
        println("\n  A B C D E F");
        for (let ligne in 0..<TAILLE) {
            printf(ligne + 1);
            for (let i in ligne * TAILLE..<(ligne + 1) * TAILLE) { printf(if (!vises[i]) " ~" else if (navires[i]) " #" else " ."); }
            println();
        }
    }
}

// « B4 » ou « b4 » : le rang de cette case ; null si elle n'existe pas.
method(int?) placeDe(texte: string) {
    let t = texte.trim().toUpper();
    let colonne = "ABCDEF".indexOf(if (t == "") "?" else t.substring(0, 1)) ?? return null;
    let ligne = t.substring(1).toInt() ?? return null;
    return if (ligne >= 1 && ligne <= TAILLE) (ligne - 1) * TAILLE + colonne else null;
}

method main() {
    println(readFile(inside("navires/regles.txt"))!.trim());
    let mer = Mer();
    var coups = 0;
    while (mer.reste() > 0) {
        mer.montre();
        let texte = readLine("Votre tir ? ") ?? { println("\nÀ bientôt !"); return; };
        let place = placeDe(texte) ?? { println("« ${texte} » n'est pas une case ; écrivez par exemple B4."); continue; };
        if (mer.estDejaVise(place)) { println("Vous avez déjà tiré là."); continue; }
        coups++;
        println(if (mer.tire(place)) "Touché !" else "Dans l'eau.");
    }
    mer.montre();
    println("Tout est coulé, en ${coups} coups.");
}

test "lit une case" {
    check(placeDe("a1") == 0 && placeDe(" F6 ") == 35 && placeDe("B4") == 19);
    check(["", "A", "A0", "A7", "G1", "4B", "A-1", "é1"].all(t => placeDe(t) == null));
}

test "cache huit cases, et sait quand tout est coulé" {
    for (let essai in 1..50) {
        let mer = Mer();
        check(mer.reste() == 8);
        for (let i in 0..<36) { mer.tire(i); }
        check(mer.reste() == 0 && mer.estDejaVise(35));
    }
}
