// Chercher, remplacer et ajouter : comparés à une version qui regarde chaque caractère, sur beaucoup de petits textes.
let LETTRES = ["a", "b", "ab", "é", "ba", "€", "aa", "x", " "];

method(string) texte(most: int) {
    var s = "";
    for (let i in 0..<random(0..most)) { s += LETTRES.pick(); }
    return s;
}
method(bool) estIci(s: string, x: string, at: int) {
    if (at + x.length > s.length) { return false; }
    for (let i in 0..<x.length) { if (s[at + i] != x[i]) { return false; } }
    return true;
}
method(int?) place(s: string, x: string) {
    for (let i in 0..s.length) { if (estIci(s, x, i)) { return i; } }
    return null;
}
method(string) remplace(s: string, x: string, by: string) {
    let parts: string[] = [];
    var i = 0;
    while (i < s.length) {
        if (estIci(s, x, i)) { parts.push(by); i += x.length; } else { parts.push(string(s[i])); i++; }
    }
    return parts.join("");
}

method main() {
    seedRandom(12);
    var faux = 0;
    for (let k in 1..4000) {
        let s = texte(40); let x = texte(3); let by = texte(3);
        if (x == "") { continue; }
        let r = s.replace(x, by);
        if (r != remplace(s, x, by) || r.length != "${r}!".length - 1) { faux++; }
        if (s.indexOf(x) != place(s, x) || s.contains(x) != (place(s, x) != null)) { faux++; }
    }
    println(faux);

    // Ajouter, y compris à un texte que quelqu'un d'autre garde.
    var s = ""; let parts: string[] = []; var garde = s; var chars = 0;
    for (let k in 1..3000) {
        let avant = s;
        match (random(0..6)) {
            0 => { s += 'x'; parts.push("x"); }
            1 => { s += 'é'; parts.push("é"); }
            2 => { s += ", "; parts.push(", "); }
            3 => { s += "1234567"; parts.push("1234567"); }
            4 => { s += "12345678"; parts.push("12345678"); }
            5 => { let t = texte(5); s += t; parts.push(t); }
            else => { garde = s; s += "\n"; parts.push("\n"); if (garde.length != s.length - 1) { faux++; } }
        }
        if (k % 100 == 0 && (s != parts.join("") || s.length != parts.map(p => p.length).sum())) { faux++; }
        if (avant.length > s.length) { faux++; }
    }
    println(faux);
    var seul = "ab"; seul += seul; seul += "c"; seul += "c"; println("${seul} ${seul.length}");
    let d: string[int] = [];
    for (let k in 1..50) { (d[k % 3] ?? "") += "k"; (d[k % 3] ?? "") += '.'; }
    println(d.values().map(v => v.length));
}
