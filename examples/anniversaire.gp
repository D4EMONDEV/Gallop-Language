// Les grandes dates d'une vie, à partir d'une date de naissance : gallop run examples/anniversaire.gp 1990-05-17
// Montre les dates : toDate, now, addDays, addYears, daysUntil, les comparaisons et le tri.

let JOURS = ["lundi", "mardi", "mercredi", "jeudi", "vendredi", "samedi", "dimanche"];
let MOIS = ["janvier", "février", "mars", "avril", "mai", "juin", "juillet", "août", "septembre",
    "octobre", "novembre", "décembre"];

struct Etape {
    nom: string;
    quand: DateTime;

    method(string) toString() {
        let jours = now().daysUntil(quand);
        let delai = match (jours) {
            0 => "aujourd'hui !";
            1 => "demain";
            -1 => "hier";
            else => if (jours > 0) "dans ${jours} jours" else "il y a ${-jours} jours";
        };
        return "${enLettres(quand)} : ${nom}, ${delai}";
    }
}

method(string) enLettres(t: DateTime) {
    return "${JOURS[t.weekday - 1]} ${t.day} ${MOIS[t.month - 1]} ${t.year}";
}

// L'âge en années à cette date.
method(int) ageLe(naissance: DateTime, t: DateTime) {
    let ans = t.year - naissance.year;
    return if (naissance.addYears(ans) > t) ans - 1 else ans;
}

method(int) main(args: string[]) {
    let texte = if (args.length > 0) args[0] else readLine("Ta date de naissance, comme 1990-05-17 : ") ?? "";
    let naissance = texte.trim().toDate();
    if (naissance == null || naissance > now()) {
        eprintln("« ${texte} » n'est pas une date de naissance possible.");
        return 1;
    }

    let age = ageLe(naissance, now());
    println("Naissance : ${enLettres(naissance)}. Âge : ${age} ans, ou ${naissance.daysUntil(now())} jours.");

    let etapes = [Etape { nom: "prochain anniversaire, ${age + 1} ans", quand: naissance.addYears(age + 1) }];
    for (let n in 10000..30000 by 5000) { etapes.push(Etape { nom: "${n} jours", quand: naissance.addDays(n) }); }
    etapes.push(Etape { nom: "un milliard de secondes", quand: naissance.addSeconds(1000000000) });
    etapes.sortBy(e => e.quand);
    for (let e in etapes) { println(e); }
    return 0;
}
