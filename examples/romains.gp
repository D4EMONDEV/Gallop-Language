// Les chiffres romains, dans les deux sens : gallop run examples/romains.gp 2026 XIV
// Montre les tests, écrits à côté du code qu'ils vérifient : gallop test examples/romains.gp

let VALEURS: int[13] = [1000, 900, 500, 400, 100, 90, 50, 40, 10, 9, 5, 4, 1];
let SIGNES: string[13] = ["M", "CM", "D", "CD", "C", "XC", "L", "XL", "X", "IX", "V", "IV", "I"];

// null si ce nombre ne s'écrit pas en chiffres romains.
method(string?) enRomain(nombre: int) {
    if (nombre < 1 || nombre > 3999) { return null; }
    var reste = nombre;
    var texte = "";
    for (let i, valeur in VALEURS) {
        while (reste >= valeur) {
            texte += SIGNES[i];
            reste -= valeur;
        }
    }
    return texte;
}

// null si ce texte n'est pas un nombre romain bien écrit.
method(int?) deRomain(texte: string) {
    var reste = texte;
    var nombre = 0;
    for (let i, signe in SIGNES) {
        while (reste.startsWith(signe)) {
            nombre += VALEURS[i];
            reste = reste.substring(signe.length);
        }
    }
    // « IIII » se lit, mais 4 s'écrit « IV ».
    return if (enRomain(nombre) == texte) nombre else null;
}

test "écrit les nombres simples" {
    check(enRomain(1)! == "I");
    check(enRomain(3)! == "III");
    check(enRomain(50)! == "L");
    check(enRomain(2026)! == "MMXXVI");
}

test "met un petit signe devant un grand" {
    check(enRomain(4)! == "IV");
    check(enRomain(1999)! == "MCMXCIX");
    check(enRomain(444)! == "CDXLIV");
}

test "refuse zéro et les nombres trop grands" {
    check(enRomain(0) == null);
    check(enRomain(4000) == null);
}

test "refuse un texte mal écrit" {
    check(deRomain("") == null);
    check(deRomain("IIII") == null);
    check(deRomain("XIV !") == null);
}

test "relit tout ce qu'il écrit" {
    for (let n in 1..3999) {
        let texte = enRomain(n);
        check(texte != null);
        check(deRomain(texte)! == n);
    }
}

method main(args: string[]) {
    for (let mot in if (args.length > 0) args else ["2026", "XIV"]) {
        println(if (let nombre = mot.toInt()) "${mot} s'écrit ${enRomain(nombre) ?? "autrement"}"
            else if (let lu = deRomain(mot)) "${mot} vaut ${lu}" else "${mot} est mal écrit");
    }
}
