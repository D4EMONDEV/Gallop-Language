// Une année inventée, pour découvrir l'application sans rien écrire.
import modele;
import montants;

private struct Habitude { libelle: string; categorie: string; moyenne: int; parMois: int; }

method(Budget) budgetDExemple(fin: DateTime) {
    seedRandom(2026);
    let b = nouveauBudget();
    b.categorie("Courses")!.limite = 40000;
    b.categorie("Loisirs")!.limite = 12000;
    b.categorie("Transport")!.limite = 15000;
    let habitudes = [
        Habitude { libelle: "Marché", categorie: "Courses", moyenne: 3200, parMois: 4 },
        Habitude { libelle: "Supermarché", categorie: "Courses", moyenne: 6100, parMois: 3 },
        Habitude { libelle: "Boulangerie", categorie: "Courses", moyenne: 640, parMois: 6 },
        Habitude { libelle: "Essence", categorie: "Transport", moyenne: 5400, parMois: 1 },
        Habitude { libelle: "Train", categorie: "Transport", moyenne: 4300, parMois: 1 },
        Habitude { libelle: "Cinéma", categorie: "Loisirs", moyenne: 1150, parMois: 2 },
        Habitude { libelle: "Restaurant", categorie: "Loisirs", moyenne: 3400, parMois: 2 },
        Habitude { libelle: "Librairie", categorie: "Loisirs", moyenne: 1900, parMois: 1 },
        Habitude { libelle: "Pharmacie", categorie: "Santé", moyenne: 1400, parMois: 1 }
    ];
    let debut = fin.debutDuMois().addMonths(-11);
    b.operations.push(chaqueMois(debut, 1, "Salaire", "Salaire", 212000));
    b.operations.push(chaqueMois(debut, 3, "Loyer", "Logement", -72000));
    b.operations.push(chaqueMois(debut, 5, "Téléphone et Internet", "Abonnements", -4498));
    b.operations.push(chaqueMois(debut, 8, "Électricité", "Logement", -6350));
    b.rattrape(fin);
    for (let m in 0..11) {
        let mois = debut.addMonths(m);
        for (let h in habitudes) {
            for (let k in 1..h.parMois) {
                let jour = mois.addDays(random(0..27));
                if (jour > fin) { continue; }
                b.operations.push(Operation { jour: jour, libelle: h.libelle, categorie: h.categorie, centimes: -h.moyenne * random(60..150) / 100 });
            }
        }
    }
    let ete = date(if (fin.month > 7) fin.year else fin.year - 1, 7, 12);
    if (ete >= debut) { b.operations.push(Operation { jour: ete, libelle: "Vacances à la mer", categorie: "Loisirs", centimes: -86000 }); }
    b.operations.push(Operation { jour: debut.addMonths(5).addDays(9), libelle: "Vélo vendu", categorie: "Autres revenus", centimes: 14000 });
    return b;
}

private method(Operation) chaqueMois(debut: DateTime, jour: int, libelle: string, categorie: string, centimes: int) {
    return Operation { jour: debut.addDays(jour - 1), libelle: libelle, categorie: categorie, centimes: centimes, chaqueMois: jour };
}

test "l'exemple remplit une année" {
    let b = budgetDExemple(date(2026, 12, 25));
    check(b.operations.length > 200 && b.operations.all(o => o.jour <= date(2026, 12, 25) && o.jour >= date(2026, 1, 1)));
    check(b.operations.all(o => b.categorie(o.categorie) != null));
    check(b.solde(date(2026, 12, 1)) > 0);
}
