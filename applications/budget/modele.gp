// Ce que contient un budget, et ce que l'on peut en calculer.
import dates;
import french;

class Categorie {
    var nom: string;
    var couleur: int;                               // son rang parmi les teintes
    var limite: int? = null;                        // ce que l'on ne veut pas dépasser par mois, en centimes
    var estRevenu: bool as "revenu" = false;
}

class Operation {
    var jour: DateTime as "date";
    var libelle: string;
    var categorie: string;
    var centimes: int;                              // négatif pour une dépense
    var chaqueMois: int? as "chaque-mois" = null;   // le jour du mois où elle revient
}

// Ce que l'on a dépensé ou gagné dans une catégorie.
struct Part {
    categorie: Categorie;
    centimes: int;          // toujours positif
}

class Budget {
    let version: int = 1;
    let categories: Categorie[] = [];
    let operations: Operation[] = [];

    method(Categorie?) categorie(nom: string) { return categories.find(c => c.nom == nom); }

    // Les opérations de ce mois, les plus récentes d'abord. `cherche` : seulement celles qui contiennent ce texte.
    method(Operation[]) duMois(mois: DateTime, cherche: string) {
        let mot = cherche.trim().toLower();
        let trouvees = operations.filter(o => o.jour.year == mois.year && o.jour.month == mois.month
            && (mot == "" || o.libelle.toLower().contains(mot) || o.categorie.toLower().contains(mot)));
        trouvees.sortBy(o => o.jour);
        trouvees.reverse();     // et le même jour, la dernière écrite d'abord
        return trouvees;
    }

    method(int) revenus(parmi: Operation[]) { return parmi.filter(o => o.centimes > 0).map(o => o.centimes).sum(); }
    method(int) depenses(parmi: Operation[]) { return -parmi.filter(o => o.centimes < 0).map(o => o.centimes).sum(); }

    // Tout ce qui reste à la fin de ce mois, depuis la première opération.
    method(int) solde(mois: DateTime) {
        let apres = mois.debutDuMois().addMonths(1);
        return operations.filter(o => o.jour < apres).map(o => o.centimes).sum();
    }

    // Où est parti l'argent, de la plus grosse dépense à la plus petite. Les catégories qui ont une limite y sont toujours.
    method(Part[]) parts(parmi: Operation[]) {
        let sommes: int[string] = [];
        for (let o in parmi) { if (o.centimes < 0) { sommes[o.categorie] = (sommes[o.categorie] ?? 0) - o.centimes; } }
        let parts: Part[] = [];
        for (let c in categories) {
            let somme = sommes[c.nom] ?? 0;
            if (somme > 0 || c.limite != null && !c.estRevenu) { parts.push(Part { categorie: c, centimes: somme }); }
        }
        parts.sortBy(p => -p.centimes);
        return parts;
    }

    // La catégorie de la dernière opération qui portait ce libellé.
    method(string?) devine(libelle: string) {
        let nom = libelle.trim().toLower();
        for (let i in operations.length - 1..0 by -1) { if (operations[i].libelle.toLower() == nom) { return operations[i].categorie; } }
        return null;
    }

    // Change le nom d'une catégorie, partout.
    method renomme(c: Categorie, nom: string) {
        for (let o in operations) { if (o.categorie == c.nom) { o.categorie = nom; } }
        c.nom = nom;
    }

    // Écrit les opérations qui reviennent chaque mois, jusqu'à ce jour. La plus récente garde la suite. Donne leur nombre.
    method(int) rattrape(jusque: DateTime) {
        var ajoutees = 0;
        for (let ancienne in operations.filter(o => o.chaqueMois != null)) {
            var o = ancienne;
            let jour = o.chaqueMois ?? 1;
            while (true) {
                let suivant = memeJour(o.jour.debutDuMois().addMonths(1), jour);
                if (suivant > jusque) { break; }
                let copie = o with { jour: suivant };
                o.chaqueMois = null;
                operations.push(copie);
                o = copie;
                ajoutees++;
            }
        }
        return ajoutees;
    }
}

// Le jour `jour` de ce mois, ou son dernier jour s'il est trop court.
private method(DateTime) memeJour(mois: DateTime, jour: int) {
    let dernier = mois.addMonths(1).addDays(-1).day;
    return date(mois.year, mois.month, min(jour, dernier));
}

method(Budget) nouveauBudget() {
    let b = Budget { };
    let noms = ["Courses", "Logement", "Transport", "Loisirs", "Santé", "Abonnements", "Autres dépenses"];
    for (let i, nom in noms) { b.categories.push(Categorie { nom: nom, couleur: i }); }
    b.categories.push(Categorie { nom: "Salaire", couleur: 2, estRevenu: true });
    b.categories.push(Categorie { nom: "Autres revenus", couleur: 5, estRevenu: true });
    return b;
}

private method(Operation) essai(jour: DateTime, libelle: string, categorie: string, centimes: int) {
    return Operation { jour: jour, libelle: libelle, categorie: categorie, centimes: centimes };
}

private method(Budget) budgetDEssai() {
    let b = nouveauBudget();
    b.operations.push(essai(date(2026, 11, 30), "Train", "Transport", -3000));
    b.operations.push(essai(date(2026, 12, 1), "Salaire", "Salaire", 200000));
    b.operations.push(essai(date(2026, 12, 24), "Marché", "Courses", -4250));
    b.operations.push(essai(date(2026, 12, 3), "Loyer", "Logement", -70000));
    b.operations.push(essai(date(2026, 12, 24), "Boulangerie", "Courses", -550));
    b.operations.push(essai(date(2027, 1, 1), "Cinéma", "Loisirs", -1100));
    return b;
}

test "montre un mois, le plus récent d'abord" {
    let b = budgetDEssai();
    let mois = b.duMois(date(2026, 12, 10), "");
    check(mois.map(o => o.libelle) == ["Boulangerie", "Marché", "Loyer", "Salaire"]);
    check(b.duMois(date(2026, 12, 1), " cour").map(o => o.libelle) == ["Boulangerie", "Marché"]);
    check(b.revenus(mois) == 200000 && b.depenses(mois) == 74800);
    check(b.solde(date(2026, 12, 1)) == 200000 - 74800 - 3000);
}

test "partage les dépenses par catégorie" {
    let b = budgetDEssai();
    b.categorie("Loisirs")!.limite = 5000;
    let parts = b.parts(b.duMois(date(2026, 12, 1), ""));
    check(parts.map(p => "${p.categorie.nom} ${p.centimes}") == ["Logement 70000", "Courses 4800", "Loisirs 0"]);
    b.renomme(b.categorie("Courses")!, "Nourriture");
    check(b.categorie("Courses") == null && b.parts(b.operations)[1].categorie.nom == "Nourriture");
    check(b.devine(" marché ") == "Nourriture" && b.devine("inconnu") == null);
}

test "répète une opération chaque mois, même le 31" {
    let b = nouveauBudget();
    b.operations.push(Operation { jour: date(2026, 1, 31), libelle: "Loyer", categorie: "Logement", centimes: -100, chaqueMois: 31 });
    check(b.rattrape(date(2026, 2, 27)) == 0);
    check(b.rattrape(date(2026, 4, 30)) == 3);
    check(b.operations.map(o => o.jour.dayAndMonth()) == ["31/01", "28/02", "31/03", "30/04"]);
    check(b.operations.filter(o => o.chaqueMois != null).map(o => o.jour.month) == [4]);
    check(b.rattrape(date(2026, 4, 30)) == 0);
}
