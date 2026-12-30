// Chercher dans un texte regarde seize octets à la fois. Ici, chaque réponse est comparée à celle d'une recherche faite lettre par lettre, sur des
// textes de toutes les longueurs, où le morceau cherché est souvent presque là.
method(int?) lentement(s: char[], x: char[], from: int) {
    for (let i in from..s.length - x.length) {
        var estLa = true;
        for (let k, c in x) { if (s[i + k] != c) { estLa = false; break; } }
        if (estLa) { return i; }
    }
    return null;
}

method(string) texte(lettres: char[]) { return lettres.map(c => "${c}").join(""); }

method(char[]) invente(longueur: int, alphabet: string) {
    let choix: char[] = [];
    for (let c in alphabet) { choix.push(c); }
    return (0..<longueur).map(_ => choix.pick());
}

method main() {
    seedRandom(12);
    var essais = 0; var trouves = 0;
    for (let tour in 1..20000) {
        let alphabet = ["ab", "aab ", "abcdefgh", "aé", "ab\n", "é€😀a"].pick();
        let s = invente(random(0..90), alphabet);
        var x = invente(random(1..(if (random(1..4) == 1) 24 else 4)), alphabet);
        if (random(1..3) == 1 && s.length > 0) {
            let i = random(0..<s.length);
            x = s.slice(i, min(s.length, i + random(1..20)));
        }
        let grand = texte(s); let petit = texte(x);

        let place = lentement(s, x, 0);
        check(grand.indexOf(petit) == place, "indexOf", grand, petit);
        check(grand.contains(petit) == (place != null), "contains", grand, petit);
        check(grand.startsWith(petit) == (place == 0), "startsWith", grand, petit);
        check(grand.endsWith(petit) == (s.length >= x.length && lentement(s, x, s.length - x.length) != null), "endsWith", grand, petit);

        let bouts: string[] = [];
        var from = 0;
        while (let i = lentement(s, x, from)) { bouts.push(texte(s.slice(from, i))); from = i + x.length; }
        bouts.push(texte(s.slice(from)));
        check(grand.split(petit) == bouts, "split", grand, petit);
        check(grand.replace(petit, "<>") == bouts.join("<>"), "replace", grand, petit);
        if (x.length == 1) { check(grand.split(x[0]) == bouts, "split", grand, petit); check(grand.indexOf(x[0]) == place, "indexOf", grand, petit); }

        var dernier: int? = null;
        for (let i in 0..s.length - x.length) { if (lentement(s, x, i) == i) { dernier = i; } }
        check(grand.lastIndexOf(petit) == dernier, "lastIndexOf", grand, petit);
        essais++;
        if (place != null) { trouves++; }
    }
    println("${essais} recherches, dont ${trouves} trouvent quelque chose");
}

method check(isGood: bool, quoi: string, grand: string, petit: string) {
    if (!isGood) { println("« ${quoi} » se trompe : « ${petit} » dans « ${grand} »"); }
}
