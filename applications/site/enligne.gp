// Ce qui s'écrit au milieu d'une phrase : **gras**, *italique*, `code`, [lien](page.md), ![image](photo.jpg).
import couleurs;

class Phrase {
    let estEnFrancais: bool;
    let adresse: (string, int, bool) => string;     // ce que devient l'adresse d'un lien, écrit à cette ligne ; vrai pour une image

    method(string) enHtml(t: string, ligne: int) {
        var sortie = "";
        var i = 0;
        var n = ligne;
        while (i < t.length) {
            let c = t[i];
            match (c) {
                '\\' => {
                    if (i + 1 < t.length && estUnSigne(t[i + 1])) { sortie += propre("${t[i + 1]}"); i += 2; continue; }
                    if (i + 1 < t.length && t[i + 1] == '\n') { sortie += "<br>"; i++; continue; }
                }
                '`' => {
                    let signes = memes(t, i);
                    if (let fin = t.substring(i + signes.length).indexOf(signes)) {
                        let code = t.substring(i + signes.length, i + signes.length + fin);
                        sortie += "<code>${propre(code.replace("\n", " "))}</code>";
                        n += code.split('\n').length - 1;
                        i += 2 * signes.length + fin;
                        continue;
                    }
                }
                '!' => {
                    if (i + 1 < t.length && t[i + 1] == '[' && let l = lienDans(t, i + 1)) {
                        sortie += "<img src=\"${propre(adresse(l.adresse, n, true))}\" alt=\"${propre(l.texte.replace("\n", " "))}\"${bulle(l.titre)} loading=\"lazy\">";
                        i = l.fin;
                        continue;
                    }
                }
                '[' => {
                    if (let l = lienDans(t, i)) {
                        sortie += "<a href=\"${propre(adresse(l.adresse, n, false))}\"${bulle(l.titre)}>${enHtml(l.texte, n)}</a>";
                        n += l.texte.split('\n').length - 1;
                        i = l.fin;
                        continue;
                    }
                }
                '<', 'h' => {
                    if (let a = adresseNue(t, i)) {
                        let vue = if (c == '<') a.substring(1, a.length - 1) else a;
                        sortie += "<a href=\"${propre(vue)}\">${propre(vue)}</a>";
                        i += a.length;
                        continue;
                    }
                }
                '*', '_', '~' => {
                    if (let e = accent(t, i)) {
                        let dedans = t.substring(i + e.signe.length, e.fin);
                        sortie += "<${e.balise}>${enHtml(dedans, n)}</${e.balise}>";
                        n += dedans.split('\n').length - 1;
                        i = e.fin + e.signe.length;
                        continue;
                    }
                }
                '\n' => {
                    n++;
                    if (sortie.endsWith("  ")) { sortie = sortie.trim() + "<br>"; }
                }
                else => {}
            }
            sortie += if (estEnFrancais) espace(t, i) else propre("${c}");
            i++;
        }
        return sortie;
    }
}

private struct Lien { texte: string; adresse: string; titre: string; fin: int; }
private struct Accent { signe: string; balise: string; fin: int; }

private method(string) bulle(titre: string) { return if (titre == "") "" else " title=\"${propre(titre)}\""; }
private method(bool) estUnSigne(c: char) { return c > ' ' && c < '0' || c > '9' && c < 'A' || c > 'Z' && c < 'a' || c > 'z' && c <= '~'; }

// Les signes identiques qui se suivent à partir de là.
private method(string) memes(t: string, depuis: int) {
    var i = depuis;
    while (i < t.length && t[i] == t[depuis]) { i++; }
    return t.substring(depuis, i);
}

// En français, « ? », « ! », « ; », « : » et les guillemets ne se séparent pas du mot voisin en fin de ligne.
private method(string) espace(t: string, i: int) {
    if (t[i] != ' ') { return propre("${t[i]}"); }
    if (i > 0 && t[i - 1] == '«') { return "\u{A0}"; }
    if (i + 1 == t.length) { return " "; }
    let estSeul = i + 2 == t.length || !estUnSigne(t[i + 2]) || t[i + 2] == ')';
    return match (t[i + 1]) {
        '»' => "\u{A0}";
        ':' => if (estSeul) "\u{A0}" else " ";
        ';', '!', '?' => if (estSeul) "\u{202F}" else " ";
        else => " ";
    };
}

// [texte](adresse "titre"), à partir du crochet.
private method(Lien?) lienDans(t: string, depuis: int) {
    let milieu = fermeture(t, depuis, '[', ']') ?? return null;
    if (milieu + 1 >= t.length || t[milieu + 1] != '(') { return null; }
    let fin = fermeture(t, milieu + 1, '(', ')') ?? return null;
    var adresse = t.substring(milieu + 2, fin).trim();
    var titre = "";
    if (adresse.endsWith("\"") && let k = adresse.indexOf(" \"")) {
        titre = adresse.substring(k + 2, max(adresse.length - 1, k + 2));
        adresse = adresse.substring(0, k).trim();
    }
    if (adresse.startsWith("<") && adresse.endsWith(">")) { adresse = adresse.substring(1, adresse.length - 1); }
    return Lien { texte: t.substring(depuis + 1, milieu), adresse: adresse, titre: titre, fin: fin + 1 };
}

private method(int?) fermeture(t: string, depuis: int, ouvre: char, ferme: char) {
    var profondeur = 0;
    var i = depuis;
    while (i < t.length) {
        let c = t[i];
        if (c == '\\') { i += 2; continue; }
        if (c == '`') { i = apresCode(t, i); continue; }
        if (c == ouvre) { profondeur++; }
        if (c == ferme) { profondeur--; if (profondeur == 0) { return i; } }
        i++;
    }
    return null;
}

private method(int) apresCode(t: string, i: int) {
    let signes = memes(t, i);
    let fin = t.substring(i + signes.length).indexOf(signes) ?? return i + signes.length;
    return i + 2 * signes.length + fin;
}

// https://exemple.fr au milieu d'une phrase, avec ou sans < >.
private method(string?) adresseNue(t: string, depuis: int) {
    let estEntoure = t[depuis] == '<';
    let suite = t.substring(depuis + (if (estEntoure) 1 else 0));
    if (!suite.startsWith("https://") && !suite.startsWith("http://") || !estEntoure && depuis > 0 && estDansUnMot(t[depuis - 1])) { return null; }
    var fin = 0;
    while (fin < suite.length && suite[fin] > ' ' && suite[fin] != '<' && suite[fin] != '>' && suite[fin] != '»' && suite[fin] != '"') { fin++; }
    if (estEntoure) { return if (fin < suite.length && suite[fin] == '>') "<${suite.substring(0, fin)}>" else null; }
    while (fin > 0 && [".", ",", ";", ":", "!", "?", ")"].contains("${suite[fin - 1]}")) { fin--; }      // la ponctuation de la phrase
    return suite.substring(0, fin);
}

// **gras**, *italique*, _italique_, ~~barré~~ : ce qui commence là, si c'est refermé.
private method(Accent?) accent(t: string, depuis: int) {
    let c = t[depuis];
    let estDouble = depuis + 1 < t.length && t[depuis + 1] == c;
    if (c == '~' && !estDouble) { return null; }
    let signe = if (estDouble) "${c}${c}" else "${c}";
    let debut = depuis + signe.length;
    if (debut >= t.length || t[debut] <= ' ' || c == '_' && depuis > 0 && estDansUnMot(t[depuis - 1])) { return null; }
    var i = debut;
    while (i + signe.length <= t.length) {
        if (t[i] == '\\') { i += 2; continue; }
        if (t[i] == '`') { i = apresCode(t, i); continue; }
        if (t[i] != c) { i++; continue; }
        let suite = memes(t, i).length;
        let convient = if (estDouble) suite >= 2 else suite != 2;
        let fin = i + suite - signe.length;                     // ***a*** : l'italique est à l'intérieur
        let apres = i + suite;
        if (convient && i > debut && t[i - 1] > ' ' && !(c == '_' && apres < t.length && estDansUnMot(t[apres]))) {
            return Accent { signe: signe, balise: if (c == '~') "del" else if (estDouble) "strong" else "em", fin: fin };
        }
        i += suite;
    }
    return null;
}

method(bool) estDansUnMot(c: char) {
    if (c >= '0' && c <= '9' || c == '_' || c.toLower() != c.toUpper()) { return true; }
    return int(c) >= 0x3040 && int(c) < 0xE000;                 // les écritures sans majuscules, comme le japonais
}

// Un texte sans ses marques, pour un titre de fenêtre ou de menu.
method(string) sansMarques(texte: string) {
    let html = Phrase { estEnFrancais: false, adresse: (a, ligne, estImage) => "" }.enHtml(texte, 0);
    var sortie = "";
    var estDehors = true;
    for (let c in html) {
        if (c == '<') { estDehors = false; }
        if (estDehors) { sortie += c; }
        if (c == '>') { estDehors = true; }
    }
    return sortie.replace("&lt;", "<").replace("&gt;", ">").replace("&quot;", "\"").replace("&amp;", "&");
}

private method(string) lu(t: string) {
    return Phrase { estEnFrancais: false, adresse: (a, ligne, estImage) => "${a}@${ligne}${if (estImage) "i" else ""}" }.enHtml(t, 1);
}

test "met en gras et en italique" {
    check(lu("un **deux** *trois* _quatre_ ~~cinq~~") == "un <strong>deux</strong> <em>trois</em> <em>quatre</em> <del>cinq</del>");
    check(lu("***a*** **a *b* c**") == "<strong><em>a</em></strong> <strong>a <em>b</em> c</strong>");
    check(lu("2 * 3 * 4, un_nom_long, 5 ** 6, *seul") == "2 * 3 * 4, un_nom_long, 5 ** 6, *seul");
    check(lu("\\*non\\* a\\b") == "*non* a\\b");
}

test "garde le code et les signes du HTML" {
    check(lu("`a < b` et `` ` ``, <b> & \"c\"") == "<code>a &lt; b</code> et <code> ` </code>, &lt;b&gt; &amp; &quot;c&quot;");
    check(lu("**a `**` b** `seul") == "<strong>a <code>**</code> b</strong> `seul");
}

test "suit les liens" {
    check(lu("[a *b*](c.md) ![d](e.png \"f\")") == "<a href=\"c.md@1\">a <em>b</em></a> <img src=\"e.png@1i\" alt=\"d\" title=\"f\" loading=\"lazy\">");
    check(lu("a\n[b](<c d.md>)\n[`]`](x_(y).md)") == "a\n<a href=\"c d.md@2\">b</a>\n<a href=\"x_(y).md@3\"><code>]</code></a>");
    check(lu("[pas un lien] (a) t[0]") == "[pas un lien] (a) t[0]");
    check(lu("Voir https://a.fr/b, ou <https://c.fr>.") == "Voir <a href=\"https://a.fr/b\">https://a.fr/b</a>, ou <a href=\"https://c.fr\">https://c.fr</a>.");
    check(lu("a  \nb\\\nc") == "a<br>\nb<br>\nc");
}

test "garde ensemble un mot et sa ponctuation" {
    let p = Phrase { estEnFrancais: true, adresse: (a, ligne, estImage) => a };
    check(p.enHtml("Oui ! « Non » : a ?", 1).replace("\u{A0}", "_").replace("\u{202F}", "-") == "Oui-! «_Non_»_: a-?");
    check(p.enHtml("a :b", 1) == "a :b".replace(" ", "\u{A0}"));
}

test "retire les marques" { check(sansMarques("**Le** `T?` & [moi](a.md)") == "Le T? & moi"); }
