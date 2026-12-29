// Le code d'une page, en couleurs : Gallop, les commandes d'un terminal, et les messages que Gallop y encadre. Le reste est montré tel quel.

private let MOTS = ["let", "var", "if", "else", "for", "while", "match", "return", "give", "break", "continue", "try", "catch", "finally", "throw", "in", "by", "with",
    "is", "or", "as", "method", "class", "struct", "enum", "interface", "exception", "extends", "implements", "constructor", "destructor", "private", "protected",
    "public", "static", "abstract", "override", "weak", "import", "test", "extern", "this", "super"];
private let VALEURS = ["true", "false", "null"];
private let TYPES = ["int", "double", "float", "string", "char", "bool", "void", "int8", "int16", "int32", "int64", "uint8", "uint16", "uint32"];

// Un texte à mettre dans du HTML : sans cela, « <b> » deviendrait du gras.
method(string) propre(texte: string) { return texte.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;").replace("\"", "&quot;"); }

method(string) enCouleurs(langue: string, texte: string) {
    return match (langue) {
        "gallop" => Peintre { texte: texte }.peins();
        "bash", "sh", "console" => reponse(texte, l => commande(l));
        else => reponse(texte, l => propre(l));
    };
}

private method(string) marque(sorte: string, texte: string) { return if (texte == "") "" else "<span class=\"${sorte}\">${propre(texte)}</span>"; }

// « $ gallop run » : ce que l'on tape ressort, ce que l'ordinateur répond reste sobre.
private method(string) commande(ligne: string) {
    if (ligne.startsWith("$ ")) { return marque("signe", "$ ") + marque("tape", ligne.substring(2)); }
    if (ligne.trim().startsWith("#")) { return marque("note", ligne); }
    let note = ligne.indexOf(" #") ?? return propre(ligne);
    return propre(ligne.substring(0, note)) + marque("note", ligne.substring(note));
}

// Ce qu'affiche un terminal : `autre` écrit une ligne ordinaire, et un message de Gallop retrouve son cadre et ses couleurs.
private method(string) reponse(texte: string, autre: (string) => string) {
    let lignes = texte.split('\n');
    let faites: string[] = [];
    while (faites.length < lignes.length) {
        let l = lignes[faites.length];
        let marge = l.substring(0, l.indexOf(l.trim()) ?? 0);
        let dit = l.substring(marge.length);
        if (dit.startsWith("╭─ ")) { faites.pushAll(cadre(marge, lignes.slice(faites.length))); }
        else if (dit.startsWith("✓ ")) { faites.push(marge + marque("reussi", "✓") + propre(dit.substring(1))); }
        else if (dit.startsWith("✗ ")) { faites.push(marge + marque("rate", "✗") + propre(dit.substring(1))); }
        else { faites.push(autre(l)); }
    }
    return faites.join("\n");
}

// Le message encadré qui commence ces lignes, qui peuvent continuer après lui. Le bord est fait des mêmes signes que dans un terminal, pour qui copie le
// message ; la feuille de style les cache, et trace à leur place un trait que rien ne coupe.
private method(string[]) cadre(marge: string, lignes: string[]) {
    let bas = rang(lignes, l => l.startsWith("${marge}╰─")) ?? return lignes.map(l => propre(l));
    var fin = bas + 1;
    if (lignes[bas] != "${marge}╰─") { while (fin < lignes.length && lignes[fin].startsWith("${marge}   ")) { fin++; } }       // une solution sur plusieurs lignes
    let dites = lignes.slice(0, fin).map(l => l.substring(min(marge.length, l.length)));
    let titre = dites[0].substring(3).split(" ── ");
    let sorte = if (titre[0] == "Erreur") "rate" else "conseil";
    let bord = (ou: string, signe: string) => marge + "<span class=\"bord ${ou} ${sorte}\">${signe}</span>";
    let suite = (morceaux: string[]) => morceaux.map(m => " ${marque(sorte, "──")} ${propre(m)}").join("");
    let estSouligne = (l: string) => l.contains("^") && l.replace("^", "").trim() == "│";
    let premiere = rang(dites, l => l.startsWith("├─") || l.startsWith("╰─"))!;
    // La phrase vient après la ligne du programme et ce qui la souligne, s'il y en a une.
    let phrase = rang(dites, estSouligne) ?? 0;
    let faites = [bord("haut", "╭─") + " ${marque("${sorte} fort", titre[0])}" + suite(titre.slice(1))];
    for (let i in 1..<dites.length) {
        let l = dites[i];
        if (l.startsWith("│")) {
            let dit = l.substring(1);
            faites.push(bord("cote", "│") + (if (estSouligne(l)) marque("${sorte} fort", dit) else if (i < premiere && i > (if (phrase < premiere) phrase else 0)) marque("fort", dit) else propre(dit)));
        } else if (l.startsWith("├─") || l.startsWith("╰─")) {
            let dit = l.substring(2);
            let mot = ["Solution", "Pourquoi"].find(m => dit.startsWith(" ${m} "));
            let morceaux = dit.split(" ── ");
            faites.push(bord(if (l.startsWith("├")) "branche" else "bas", l.substring(0, 2)) + (if (mot == null) propre(morceaux[0]) + suite(morceaux.slice(1))
                else " ${marque(if (mot == "Solution") "reussi fort" else "pourquoi fort", mot)}" + propre(dit.substring(9))));
        } else { faites.push(marge + propre(l)); }
    }
    return faites;
}

private method(int?) rang(lignes: string[], convient: (string) => bool) { return (0..<lignes.length).toArray().find(i => convient(lignes[i])); }

private class Peintre {
    let texte: string;
    private var i: int = 0;

    method(string) peins() {
        var sortie = "";
        while (i < texte.length) {
            let debut = i;
            let c = texte[i];
            if (c == '/' && suit("//")) {
                while (i < texte.length && texte[i] != '\n') { i++; }
                sortie += marque("note", texte.substring(debut, i));
            } else if (c == '/' && suit("/*")) {
                i += 2;
                while (i < texte.length && !suit("*/")) { i++; }
                i = min(i + 2, texte.length);
                sortie += marque("note", texte.substring(debut, i));
            } else if (c is '"' or '\'') {
                chaine(c);
                sortie += marque("texte", texte.substring(debut, i));
            } else if (c >= '0' && c <= '9') {
                // 1..10 n'est pas un nombre à virgule.
                while (i < texte.length && (estDansUnNom(texte[i]) || texte[i] == '.' && i + 1 < texte.length && texte[i + 1] >= '0' && texte[i + 1] <= '9')) { i++; }
                sortie += marque("nombre", texte.substring(debut, i));
            } else if (estDansUnNom(c)) {
                while (i < texte.length && estDansUnNom(texte[i])) { i++; }
                let mot = texte.substring(debut, i);
                sortie += if (MOTS.contains(mot) && !(mot == "give" && suit("("))) marque("mot", mot)     // give(3) appelle une méthode
                    else if (VALEURS.contains(mot)) marque("nombre", mot)
                    else if (TYPES.contains(mot) || c != c.toLower() && mot != mot.toUpper()) marque("type", mot)
                    else if (suit("(")) marque("appel", mot)
                    else propre(mot);
            } else {
                i++;
                sortie += propre("${c}");
            }
        }
        return sortie;
    }

    private method(bool) suit(signes: string) { return i + signes.length <= texte.length && texte.substring(i, i + signes.length) == signes; }

    // Jusqu'à la fin de ce texte ; dans ${...}, un autre peut commencer.
    private method chaine(borne: char) {
        let estLongue = borne == '"' && suit("\"\"\"");
        i += if (estLongue) 3 else 1;
        while (i < texte.length) {
            let c = texte[i];
            if (c == '\\') { i = min(i + 2, texte.length); continue; }
            if (borne == '"' && suit("\${")) { i += 2; expression(); continue; }
            if (estLongue && suit("\"\"\"")) { i += 3; return; }
            if (!estLongue && (c == borne || c == '\n')) { if (c == borne) { i++; } return; }
            i++;
        }
    }

    private method expression() {
        var profondeur = 1;
        while (i < texte.length && profondeur > 0) {
            let c = texte[i];
            if (c is '"' or '\'') { chaine(c); continue; }
            if (c == '{') { profondeur++; }
            if (c == '}') { profondeur--; }
            i++;
        }
    }
}

private method(bool) estDansUnNom(c: char) { return c >= '0' && c <= '9' || c == '_' || c.toLower() != c.toUpper(); }

// Les couleurs, écrites de façon courte : [mot|let].
private method(string) vu(langue: string, texte: string) {
    return enCouleurs(langue, texte).replace("<span class=\"", "[").replace("</span>", "]").replace("\">", "|");
}

test "colorie Gallop" {
    check(vu("gallop", "let x = 12; // un") == "[mot|let] x = [nombre|12]; [note|// un]");
    check(vu("gallop", "a.b(1..10, 2.5, null)") == "a.[appel|b]([nombre|1]..[nombre|10], [nombre|2.5], [nombre|null])");
    check(vu("gallop", "method(int) f(p: Point, MAX: int[])") == "[mot|method]([type|int]) [appel|f](p: [type|Point], MAX: [type|int][])");
    check(vu("gallop", "a < b && c") == "a &lt; b &amp;&amp; c");
    check(vu("gallop", "a /* un\n// deux */ / 2 /* fin") == "a [note|/* un\n// deux */] / [nombre|2] [note|/* fin]");
}

test "suit les textes jusqu'au bout" {
    check(vu("gallop", "f(\"a\\\"b\", 'c')") == "[appel|f]([texte|&quot;a\\&quot;b&quot;], [texte|'c'])");
    check(vu("gallop", "\"x \${f(\"}\", 2)} y\" + z") == "[texte|&quot;x \${f(&quot;}&quot;, 2)} y&quot;] + z");
    check(vu("gallop", "\"\"\"\n  \"a\"\n\"\"\"; b") == "[texte|&quot;&quot;&quot;\n  &quot;a&quot;\n&quot;&quot;&quot;]; b");
    check(vu("gallop", "\"pas fini\nlet") == "[texte|&quot;pas fini]\n[mot|let]");
}

test "encadre les messages" {
    check(vu("text", "╭─ Erreur ── a.gp:2:1\n│\n│  a < b\n│  ^^^\n│  Non.\n│\n├─ a.gp:1:5 ── Ici\n│  let a\n│      ^\n╰─ Solution : l'une\n   ou l'autre.\n\n1 erreur") == """
        [bord haut rate|╭─] [rate fort|Erreur] [rate|──] a.gp:2:1
        [bord cote rate|│]
        [bord cote rate|│]  a &lt; b
        [bord cote rate|│][rate fort|  ^^^]
        [bord cote rate|│][fort|  Non.]
        [bord cote rate|│]
        [bord branche rate|├─] a.gp:1:5 [rate|──] Ici
        [bord cote rate|│]  let a
        [bord cote rate|│][rate fort|      ^]
        [bord bas rate|╰─] [reussi fort|Solution] : l'une
           ou l'autre.

        1 erreur
        """.trim());
    check(vu("console", "✗ un\n  ╭─ Conseil ── gallop\n  │\n  │  Deux.\n  ╰─\n✓ trois") == """
        [rate|✗] un
          [bord haut conseil|╭─] [conseil fort|Conseil] [conseil|──] gallop
          [bord cote conseil|│]
          [bord cote conseil|│][fort|  Deux.]
          [bord bas conseil|╰─]
        [reussi|✓] trois
        """.trim());
    check(vu("text", "╭─ pas\nfini") == "╭─ pas\nfini");
}

test "colorie un terminal" {
    check(vu("console", "$ ls -l\nrien # ici\n# note") == "[signe|$ ][tape|ls -l]\nrien[note| # ici]\n[note|# note]");
    check(vu("json", "{\"a\": 1}") == "{&quot;a&quot;: 1}");
}
