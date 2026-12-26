// Créer, décaler, comparer et trier des dates.
struct Fete { nom: string; quand: DateTime; }
class Agenda {
    var debut: DateTime = date(2026, 1, 1);
    let jours: string[DateTime] = [];
    method avance(n: int) { debut = debut.addDays(n); }
}

method(string) jour(t: DateTime) { return "${t.year}-${t.month}-${t.day} (${t.weekday})"; }

method creer() {
    println(date(2026, 12, 25));
    println(date(2026, 12, 25).weekday);
    println(date(2026, 12, 31, 20, 30));
    println(date(2026, 12, 31, 23, 59, 59));
    println("${jour(date(1, 1, 1))} ${jour(date(9999, 12, 31))} ${jour(date(2000, 2, 29))} ${jour(date(1970, 1, 1))}");
    let annee = 2024;
    println(jour(date(annee, annee / 1012, annee - 1995)));
    var mois = 3;
    let change = () => { mois = 9; return 15; };
    println("${jour(date(2026, mois, change()))} ${mois}");     // les arguments se calculent de gauche à droite
    println(date(2026, 1, 1) == DateTime { year: 2026, month: 1, day: 1, hour: 0, minute: 0, second: 0, weekday: 4 });
    let lundi = DateTime { year: 2026, month: 1, day: 1, hour: 0, minute: 0, second: 0, weekday: 1 };
    println("${lundi == date(2026, 1, 1)} ${lundi < date(2026, 1, 1)} ${lundi <= date(2026, 1, 1)}");   // mal remplie
}

method decaler() {
    let t = date(2026, 1, 31);
    println("${t.addDays(10)} ${t.addDays(-31)} ${t.addDays(0) == t}");
    println("${jour(t.addMonths(1))} ${jour(t.addMonths(3))} ${jour(t.addMonths(12))} ${jour(t.addMonths(-2))} ${jour(t.addMonths(-25))}");
    println("${jour(date(2024, 2, 29).addYears(1))} ${jour(date(2024, 2, 29).addYears(-4))} ${jour(date(2024, 2, 29).addYears(-124))}");
    println("${t.addHours(36)} ${t.addMinutes(-1)} ${t.addSeconds(86399)}");
    println(date(2026, 12, 31, 23, 59, 59).addSeconds(1));
    println("${date(2026, 5, 31, 8, 15, 30).addMonths(1)} ${date(2026, 5, 31, 8, 15, 30).addDays(400).addDays(-400)}");
    println("${jour(date(1, 1, 1).addDays(-1))} ${jour(date(1, 3, 1).addYears(-1))} ${jour(date(1, 1, 1).addYears(-401))}");
    println("${date(1, 1, 1).addYears(-6)} ${date(9999, 12, 31).addDays(1)}");
    println(t);                                         // jamais modifiée
    println("${date(1969, 12, 31, 12, 0).addHours(1)} ${date(1900, 1, 1, 0, 0, 5).addSeconds(-10)} ${jour(date(1969, 12, 28).addDays(0))}");
    println("${date(2000, 2, 28).addDays(1)} ${date(2000, 3, 1).addDays(-1)} ${date(2400, 2, 29, 23, 0).addHours(1)} ${date(1600, 2, 28).addDays(1)}");
    let faux = DateTime { year: 2025, month: 13, day: 32, hour: 25, minute: 61, second: 0, weekday: 0 };
    println("${faux.addDays(0)} ${jour(faux.addMonths(0))}");
}

method mesurer() {
    let noel = date(2026, 12, 25);
    let veille = date(2026, 12, 24, 23, 59, 59);
    println("${veille.daysUntil(noel)} ${noel.daysUntil(veille)} ${veille.secondsUntil(noel)} ${noel.secondsUntil(veille)}");
    println("${date(2026, 12, 23, 20, 55, 41).daysUntil(noel)} ${date(2026, 12, 23, 20, 55, 41).secondsUntil(noel)}");
    println("${date(1, 1, 1).daysUntil(date(9999, 12, 31))} ${date(1969, 12, 31, 12, 0).daysUntil(date(1970, 1, 1))} "
        + "${date(1969, 12, 30, 12, 0).daysUntil(date(1969, 12, 31))}");
    println("${veille < noel} ${veille > noel} ${noel <= noel} ${noel >= noel} ${noel < noel} ${noel != veille}");
    println(noel < now() || now() < noel || noel.daysUntil(now()) == 0);
    if (now() > date(2026, 1, 1) && now().addDays(1) > now()) { println("plus tard"); }
}

method trier() {
    let a = date(2027, 1, 1); let b = date(2026, 12, 25); let c = date(2026, 12, 25, 0, 0, 1);
    let t = [a, c, b, a];
    t.sort();
    println(t);
    t.sortBy(x => -x.day);
    println(t);
    var fixe: DateTime[3] = [a, b, c];
    let avant = fixe;
    fixe.sort();
    println("${fixe} ${avant == fixe} ${avant[0]}");
    let fetes = [Fete { nom: "an", quand: a }, Fete { nom: "noël", quand: b }];
    fetes.sortBy(f => f.quand);
    println(fetes);
    fetes.sortBy(f => { return f.quand.addYears(if (f.nom == "an") -1 else 0); });
    println(fetes.map(f => f.nom).join(" "));
    fetes.sortBy(quandEst);
    println(fetes.map(f => f.nom).join(" "));
    println("${t.contains(b)} ${t.indexOf(a) ?? -1} ${t.any(x => x < b)}");
    let vide: DateTime[] = [];
    vide.sort();
    println(vide);
    let agenda = Agenda { };
    agenda.avance(45);
    agenda.jours[agenda.debut] = "rendez-vous";
    println("${agenda.debut} ${agenda.jours[date(2026, 2, 15)] ?? "rien"}");
}
method(DateTime) quandEst(f: Fete) { return f.quand; }

method lire() {
    for (let s in ["2026-12-25", "2026-12-25 20:05", "2026-12-25 20:05:41", "2024-02-29", "0001-01-01", "9999-12-31 23:59:59",
        "2026-02-29", "2026-13-01", "2026-00-10", "2026-01-00", "0000-01-01", "2026-12-25 24:00", "2026-12-25 23:60",
        "2026-12-25 23:59:60", "2026-1-2", "", "2026-12-25 ", "2026/12/25", "2026-12-25T20:05", "2026-12-25 20-05", "2026-12-25 20:05-41",
        "+026-12-25", "2026-12-2é", "aaaa-bb-cc", "2026-12-25 20:05:4", "2026-12:25", "2026-12-25 20", "2026-1/-05", "2026-12-1/"]) {
        let t = s.toDate();
        println("« ${s} » ${if (t == null) "null" else jour(t) + " ${t}"}");
    }
    let t = now();
    println("${t}".toDate()! == t);
    println("2026-12-25".toDate()?.day ?? 0);
}

method main() { creer(); decaler(); mesurer(); trier(); lire(); }
