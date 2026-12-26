// Les rendez-vous d'un texte, rangés par jour. Montre les méthodes que l'on ajoute à un type qui existe déjà, la copie d'une valeur
// dont on change quelques champs, et le nom que l'on donne à une valeur quand elle n'est pas null.

let JOURS = ["lundi", "mardi", "mercredi", "jeudi", "vendredi", "samedi", "dimanche"];

// Elles s'appellent comme celles du langage : jour.nomDuJour(). À l'intérieur, on écrit « weekday » comme dans DateTime.
method(string) DateTime.nomDuJour() { return JOURS[weekday - 1]; }
method(string) DateTime.jourEtMois() { return "${day.alignRight(2, '0')}/${month.alignRight(2, '0')}"; }

// « 06 12-34 » : seulement les chiffres.
method(string) string.chiffres() { return filter(c => c >= '0' && c <= '9'); }

// Pour des tableaux de n'importe quoi.
method(T?) T[].dernier<T>() { return if (length > 0) this[length - 1] else null; }

struct RendezVous {
    jour: DateTime;
    quoi: string;
    telephone: string?;
}

// « 2026-12-28 dentiste 06 12-34 » ; null si la ligne ne commence pas par une date.
method(RendezVous?) lis(ligne: string) {
    if (let jour = ligne.split(' ')[0].toDate()) {
        let suite = ligne.substring(ligne.split(' ')[0].length).trim();
        let numero = suite.chiffres();
        let quoi = suite.filter(c => c < '0' || c > '9').replace("-", " ").trim();
        return RendezVous { jour: jour, quoi: quoi, telephone: if (numero != "") numero else null };
    }
    return null;
}

method main() {
    let texte = """
        2026-12-28 dentiste 06 12-34
        demain peut-être
        2026-12-30 piscine
        2026-12-29 garage 04 72 00
        """;
    let agenda: RendezVous[] = [];
    for (let ligne in texte.split("\n")) {
        if (let r = lis(ligne)) { agenda.push(r); } else { println("Incompris : ${ligne}"); }
    }
    agenda.sortBy(r => r.jour);

    // La piscine, c'est toutes les semaines : la même chose, un autre jour.
    if (let dernier = agenda.dernier()) {
        for (let semaine in 1..2) { agenda.push(dernier with { jour: dernier.jour.addDays(7 * semaine) }); }
    }
    for (let r in agenda) {
        let appel = if (let numero = r.telephone) " (appeler le ${numero})" else "";
        println("${r.jour.nomDuJour().alignLeft(9)}${r.jour.jourEtMois()}  ${r.quoi}${appel}");
    }
}

test "lit une ligne" {
    check(lis("rien") == null);
    let r = lis("2026-12-28 dentiste 06 12-34")!;
    check(r == RendezVous { jour: date(2026, 12, 28), quoi: "dentiste", telephone: "061234" });
    check(r.jour.nomDuJour() == "lundi");
}
