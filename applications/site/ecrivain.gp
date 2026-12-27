// Écrit le HTML d'une page du site. Le paquet markdown fait l'essentiel ; ici se trouve ce qui est propre à ce programme.
import couleurs;
import markdown;

class Ecrivain extends HtmlWriter {
    let estEnFrancais: bool;
    let adresse: (string, int, bool) => string;     // ce que devient l'adresse d'un lien, écrit à cette ligne ; vrai pour une image
    let voisines: () => string;                     // [[pages]] : la liste des pages voisines

    override method(string?) address(link: string, line: int, isImage: bool) { return adresse(link, line, isImage).replace(" ", "%20"); }

    override method(string) heading(h: Heading) {
        let lien = "<a class=\"ancre\" href=\"#${propre(h.anchor)}\" aria-label=\"Lien vers ce titre\">#</a>";
        return "<h${h.level} id=\"${propre(h.anchor)}\">${phrase(h.text, h.line)}${lien}</h${h.level}>";
    }

    override method(string) paragraph(text: string, line: int) { return if (text == "[[pages]]") voisines() else super.paragraph(text, line); }

    override method(string) code(language: string, text: string) { return "<pre><code>${enCouleurs(language, text)}</code></pre>"; }

    // Un tableau trop large défile seul, sans élargir la page.
    override method(string) table(sides: Side[], rows: string[][], line: int) {
        let rangee = (r: int, balise: string) => {
            var html = "";
            for (let i, cote in sides) {
                let style = match (cote) { None => ""; Left => " class=\"gauche\""; Center => " class=\"centre\""; Right => " class=\"droite\""; };
                let texte = if (i < rows[r].length) rows[r][i] else "";
                html += "<${balise}${style}>${phrase(texte, if (r == 0) line else line + r + 1)}</${balise}>";
            }
            return "<tr>${html}</tr>";
        };
        var corps = "";
        for (let r in 1..<rows.length) { corps += rangee(r, "td") + "\n"; }
        let tete = if (rows[0].all(t => t == "")) "" else "<thead>${rangee(0, "th")}</thead>\n";
        return "<div class=\"tableau\"><table>\n${tete}<tbody>\n${corps}</tbody>\n</table></div>";
    }

    // En français, « ? », « ! », « ; », « : » et les guillemets ne se séparent pas du mot voisin en fin de ligne.
    override method(string) space(text: string, at: int) {
        if (!estEnFrancais) { return " "; }
        if (at > 0 && text[at - 1] == '«') { return "\u{A0}"; }
        if (at + 1 == text.length) { return " "; }
        let estSeul = at + 2 == text.length || !estUnSigne(text[at + 2]) || text[at + 2] == ')';
        return match (text[at + 1]) {
            '»' => "\u{A0}";
            ':' => if (estSeul) "\u{A0}" else " ";
            ';', '!', '?' => if (estSeul) "\u{202F}" else " ";
            else => " ";
        };
    }
}

private method(bool) estUnSigne(c: char) { return c > ' ' && c < '0' || c > '9' && c < 'A' || c > 'Z' && c < 'a' || c > 'z' && c <= '~'; }

private method(string) lu(texte: string, estEnFrancais: bool) {
    return Ecrivain { allowsHtml: true, estEnFrancais: estEnFrancais, adresse: (a, ligne, estImage) => "${a}@${ligne}${if (estImage) "i" else ""}", voisines: () => "LISTE" }
        .write(parseMarkdown(texte));
}

test "garde ensemble un mot et sa ponctuation" {
    check(lu("Oui ! « Non » : a ?", true).replace("\u{A0}", "_").replace("\u{202F}", "-") == "<p>Oui-! «_Non_»_: a-?</p>");
    check(lu("a :b", true) == "<p>a\u{A0}:b</p>" && lu("Oui !", false) == "<p>Oui !</p>");
}

test "écrit les titres, les liens et la liste des pages à sa façon" {
    check(lu("# Un *deux*\n[a](b.md)\n![c](d e.png)", false) == "<h1 id=\"un-deux\">Un <em>deux</em><a class=\"ancre\" href=\"#un-deux\" aria-label=\"Lien vers ce titre\">#</a></h1>\n"
        + "<p><a href=\"b.md@2\">a</a>\n<img src=\"d%20e.png@3i\" alt=\"c\" loading=\"lazy\"></p>");
    check(lu("[[pages]]\n\n```gallop\nlet x;\n```\n\n<br>\n", false) == "LISTE\n<pre><code><span class=\"mot\">let</span> x;</code></pre>\n<br>");
}
