// Des montants et des dates, tels qu'on les lit et qu'on les écrit en français. Un montant est un nombre entier de centimes : aucune
// addition ne perd un centime, comme il arriverait avec des nombres à virgule.

private let ESPACE = '\u{a0}';      // une espace qui ne se coupe pas

// -1 234,50 €
method(string) euros(centimes: int) { return "${nombre(centimes)}${ESPACE}€"; }

// Avec son signe, même s'il est positif : +1 850,00 €
method(string) eurosSignes(centimes: int) { return (if (centimes > 0) "+" else "") + euros(centimes); }

// Sans les centimes : 1 234 €
method(string) eurosRonds(centimes: int) {
    let entiers = (abs(centimes) + 50) / 100;
    return "${if (centimes < 0 && entiers > 0) "-" else ""}${parMilliers(entiers)}${ESPACE}€";
}

// -1 234,50
method(string) nombre(centimes: int) {
    let n = abs(centimes);
    return "${if (centimes < 0) "-" else ""}${parMilliers(n / 100)},${(n % 100).alignRight(2, '0')}";
}

private method(string) parMilliers(n: int) {
    return if (n < 1000) "${n}" else "${parMilliers(n / 1000)}${ESPACE}${(n % 1000).alignRight(3, '0')}";
}

// Les centimes de « 1 234,5 », « 12.50 € » ou « -3 » ; null si ce n'est pas un montant.
method(int?) lisMontant(texte: string) {
    let net = texte.replace(" ", "").replace("${ESPACE}", "").replace("\u{202f}", "").replace("€", "").replace(".", ",");
    let estNegatif = net.startsWith("-");
    let parts = (if (estNegatif || net.startsWith("+")) net.substring(1) else net).split(",");
    if (parts.length > 2 || parts[0].length > 12 || !parts[0].estNombre()) { return null; }
    var centimes = parts[0].toInt()! * 100;
    if (parts.length == 2) {
        if (parts[1].length > 2 || !parts[1].estNombre()) { return null; }
        centimes += parts[1].alignLeft(2, '0').toInt()!;
    }
    return if (estNegatif) -centimes else centimes;
}

private method(bool) string.estNombre() { return this != "" && all(c => c >= '0' && c <= '9'); }

// --- Dates ---

let MOIS = ["Janvier", "Février", "Mars", "Avril", "Mai", "Juin", "Juillet", "Août", "Septembre", "Octobre", "Novembre", "Décembre"];
let MOIS_COURTS = ["Janv.", "Févr.", "Mars", "Avril", "Mai", "Juin", "Juil.", "Août", "Sept.", "Oct.", "Nov.", "Déc."];
let JOURS = ["lundi", "mardi", "mercredi", "jeudi", "vendredi", "samedi", "dimanche"];

method(DateTime) aujourdhui() { return now().sansHeure(); }
method(DateTime) DateTime.sansHeure() { return date(year, month, day); }
method(DateTime) DateTime.debutDuMois() { return date(year, month, 1); }

method(string) DateTime.nomDuMois() { return "${MOIS[month - 1]} ${year}"; }
method(string) DateTime.jourCourt() { return "${day.alignRight(2, '0')}/${month.alignRight(2, '0')}"; }
method(string) DateTime.jourComplet() { return "${jourCourt()}/${year}"; }

// La date de « 24/12/2026 », « 24/12/26 », « 24/12 », « 24 », « 2026-12-24 » ou « hier » ; null si elle n'existe pas. Ce qui manque est
// pris dans `repere`.
method(DateTime?) lisJour(texte: string, repere: DateTime) {
    let net = texte.trim().toLower();
    if (net == "aujourd'hui") { return repere; }
    if (net == "hier") { return repere.addDays(-1); }
    let estALEnvers = net.contains('-');
    let parts = net.replace("-", "/").replace(".", "/").split("/");
    if (parts.length > 3 || estALEnvers && parts.length != 3 || !parts.all(p => p.estNombre() && p.length <= 4)) { return null; }
    let nombres = parts.map(p => p.toInt()!);
    if (estALEnvers) { nombres.reverse(); }
    let mois = if (nombres.length > 1) nombres[1] else repere.month;
    var annee = if (nombres.length > 2) nombres[2] else repere.year;
    if (annee < 100) { annee += 2000; }
    return "${annee.alignRight(4, '0')}-${mois.alignRight(2, '0')}-${nombres[0].alignRight(2, '0')}".toDate();
}

test "écrit un montant" {
    check(euros(123450) == "1\u{a0}234,50\u{a0}€");
    check(euros(-5) == "-0,05\u{a0}€");
    check(euros(100000000007) == "1\u{a0}000\u{a0}000\u{a0}000,07\u{a0}€");
    check(eurosSignes(100) == "+1,00\u{a0}€" && eurosSignes(0) == "0,00\u{a0}€");
    check(eurosRonds(149) == "1\u{a0}€" && eurosRonds(-150) == "-2\u{a0}€" && eurosRonds(-20) == "0\u{a0}€");
}

test "lit un montant" {
    let lus = ["42,50", "42.5", " 1 234,50 €", "-3", "+3", "0,07", "12"].map(t => lisMontant(t) ?? -999);
    check(lus == [4250, 4250, 123450, -300, 300, 7, 1200]);
    for (let faux in ["", "€", "abc", "1,234", "1,2,3", ",5", "5,", "--1", "1-2", "9999999999999", "²"]) { check(lisMontant(faux) == null); }
    for (let i in 1..500) {
        let n = random(-10000000..10000000);
        check(lisMontant(euros(n)) == n);
    }
}

test "lit une date" {
    let noel = date(2026, 12, 25);
    for (let texte in ["25/12/2026", "25/12/26", "25/12", "25", " 2026-12-25 ", "25.12.2026", "Aujourd'hui"]) {
        check((lisJour(texte, noel) ?? now()) == noel);
    }
    check((lisJour("hier", date(2026, 3, 1)) ?? noel) == date(2026, 2, 28));
    check((lisJour("1/2", noel) ?? noel) == date(2026, 2, 1));
    for (let faux in ["", "/", "31/02", "32", "25/13/2026", "a/b", "12-25", "25/12/2026/1", "0", "-5"]) { check(lisJour(faux, noel) == null); }
}
