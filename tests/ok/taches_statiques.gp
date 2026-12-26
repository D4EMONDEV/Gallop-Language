// Chaque tâche a sa propre copie des champs « static ».
class Porte {
    let nom: string;
    destructor() { println("${nom} se ferme"); }
}

class Maison {
    static var nom: string = "vide";
    static var pieces: string[] = [];
    static var entree: Porte? = null;
    static weak var vue: Porte? = null;
    static var cles: int[string] = [];

    static method(string) decrit() {
        return "${nom} ${pieces} ${entree?.nom ?? "?"} ${vue?.nom ?? "rien"} ${vue == entree} ${cles}";
    }
}

method main() {
    println(start(() => Maison.decrit()).wait());
    Maison.nom = "grande".toUpper();
    Maison.pieces.push("cuisine");
    Maison.entree = Porte { nom: "la porte" };
    Maison.vue = Maison.entree;
    Maison.cles["cave"] = 3;
    println(Maison.decrit());

    // La copie de la porte se ferme avec la tâche.
    println(start(() => {
        Maison.pieces.push("grenier");
        Maison.cles["grenier"] = 4;
        return Maison.decrit();
    }).wait());
    println(Maison.decrit());

    // Une tâche en lance une autre : elle lui donne une copie de la sienne.
    println(start(() => {
        Maison.pieces.push("salon");
        return start(() => Maison.decrit()).wait();
    }).wait());

    // Chacune repart des champs du programme, même si un fil en fait plusieurs.
    println([1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12].map(i => i).filter(i => {
        let t = start(() => { Maison.pieces.push("chambre ${i}"); return Maison.pieces.length; });
        return t.wait() != 2;
    }));
    println(Maison.pieces);
}
