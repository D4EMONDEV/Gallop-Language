// Un bulletin de notes : une absence s'écrit null. Montre des tableaux emboîtés dont certaines valeurs manquent.

let MATIERES = ["Maths", "Français", "Dessin"];

// La moyenne des notes présentes, ou null s'il n'y en a aucune.
method(double?) moyenne(notes: double?[]) {
    var total = 0.0;
    var nombre = 0;
    for (let note in notes) {
        if (note != null) {
            total += note;
            nombre++;
        }
    }
    return if (nombre > 0) total / nombre else null;
}

method(string) texte(note: double?) { return if (note != null) "${note}" else "absent"; }

method main() {
    let bulletin: double?[][string] = [
        "Zoé": [12, 16, 15.5],
        "Luc": [null, null, null],
        "Épona": [18, null, 16],
    ];
    println("${"".alignLeft(8)}${MATIERES.map(m => m.alignRight(10)).join("")}${"Moyenne".alignRight(10)}");
    for (let nom, notes in bulletin) {
        let ligne = notes.map(n => texte(n).alignRight(10)).join("");
        println("${nom.alignLeft(8)}${ligne}${texte(moyenne(notes)).alignRight(10)}");
    }
}

test "ne compte pas les absences" {
    let classe: double?[][] = [[12, 15], [null, null], [10]];
    check(classe.map(notes => moyenne(notes)) == [13.5, null, 10]);
}
