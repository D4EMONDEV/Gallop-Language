// Lit un texte tel qu'on l'écrit, « # Titre », « - point », « | tableau | », et le découpe en blocs. C'est l'essentiel de Markdown.

struct Ligne { numero: int; texte: string; }

struct Probleme {
    fichier: string;
    ligne: int;         // 0 : le fichier entier
    message: string;

    method(string) toString() { return "${fichier}${if (ligne > 0) ":${ligne}" else ""} : ${message}"; }
}

enum Cote { Libre, Gauche, Centre, Droite }

enum Bloc {
    Titre(niveau: int, texte: string, ligne: int),
    Paragraphe(texte: string, ligne: int),
    Code(langue: string, texte: string),
    Liste(depart: int, points: Bloc[][], estAeree: bool),       // `depart` : son premier numéro, ou -1 si elle n'en a pas
    Tableau(cotes: Cote[], rangees: string[][], ligne: int),    // la première rangée est l'en-tête
    Citation(blocs: Bloc[]),
    Html(texte: string),
    Trait,
    Pages                                                       // [[pages]] : la liste des pages voisines
}

private struct Marque { depart: int; signe: char; largeur: int; }

class Decoupe {
    let fichier: string;
    let problemes: Probleme[];

    method(Bloc[]) blocs(lignes: Ligne[]) {
        let faits: Bloc[] = [];
        var i = 0;
        while (i < lignes.length) {
            let ligne = lignes[i];
            let texte = ligne.texte.trim();
            if (texte == "") { i++; continue; }
            if (cloture(texte) != null) { i = code(lignes, i, faits); continue; }
            if (texte.startsWith("<!--")) { i = commentaire(lignes, i); continue; }
            if (let niveau = niveauDeTitre(texte)) {
                faits.push(Bloc.Titre(niveau, sansDieses(texte.substring(niveau)), ligne.numero));
                i++;
                continue;
            }
            if (estUnTrait(texte)) { faits.push(Bloc.Trait); i++; continue; }
            if (texte == "[[pages]]") { faits.push(Bloc.Pages); i++; continue; }
            if (texte.startsWith(">")) {
                let dedans: Ligne[] = [];
                while (i < lignes.length && lignes[i].texte.trim().startsWith(">")) {
                    let suite = lignes[i].texte.trim().substring(1);
                    dedans.push(lignes[i] with { texte: if (suite.startsWith(" ")) suite.substring(1) else suite });
                    i++;
                }
                faits.push(Bloc.Citation(blocs(dedans)));
                continue;
            }
            if (marqueDe(ligne.texte) != null) { i = liste(lignes, i, faits); continue; }
            if (texte.contains('|') && i + 1 < lignes.length && let cotes = cotesDe(lignes[i + 1].texte)) { i = tableau(lignes, i, cotes, faits); continue; }
            if (estDuHtml(texte)) {
                let brut: string[] = [];
                while (i < lignes.length && lignes[i].texte.trim() != "") { brut.push(lignes[i].texte); i++; }
                faits.push(Bloc.Html(brut.join("\n")));
                continue;
            }
            let morceaux: string[] = [];
            while (i < lignes.length && (morceaux.length == 0 || !commenceUnBloc(lignes[i].texte))) {
                morceaux.push(debut(lignes[i].texte));
                i++;
            }
            faits.push(Bloc.Paragraphe(morceaux.join("\n"), ligne.numero));
        }
        return faits;
    }

    // ```gallop ... ```, sans rien changer à ce qui est entre les deux.
    private method(int) code(lignes: Ligne[], depuis: int, faits: Bloc[]) {
        let premiere = lignes[depuis].texte;
        let signes = cloture(premiere.trim())!;
        let decalage = retrait(premiere);
        let dedans: string[] = [];
        var i = depuis + 1;
        while (i < lignes.length) {
            let t = lignes[i].texte;
            if (t.trim().startsWith(signes) && t.trim().all(c => c == signes[0])) { break; }
            dedans.push(t.substring(min(retrait(t), decalage)));
            i++;
        }
        if (i == lignes.length) { problemes.push(Probleme { fichier: fichier, ligne: lignes[depuis].numero, message: "ce code n'est jamais refermé par ${signes}" }); }
        faits.push(Bloc.Code(premiere.trim().substring(signes.length).trim(), dedans.join("\n")));
        return i + 1;
    }

    private method(int) commentaire(lignes: Ligne[], depuis: int) {
        for (let i in depuis..<lignes.length) { if (lignes[i].texte.contains("-->")) { return i + 1; } }
        problemes.push(Probleme { fichier: fichier, ligne: lignes[depuis].numero, message: "ce commentaire n'est jamais refermé par -->" });
        return lignes.length;
    }

    // Les points qui se suivent, chacun avec ce qui est écrit sous lui : une suite, une autre liste, du code.
    private method(int) liste(lignes: Ligne[], depuis: int, faits: Bloc[]) {
        let premiere = marqueDe(lignes[depuis].texte)!;
        let points: Bloc[][] = [];
        var estAeree = false;
        var i = depuis;
        while (i < lignes.length) {
            let m = marqueDe(lignes[i].texte) ?? break;
            if (m.signe != premiere.signe || estUnTrait(lignes[i].texte.trim())) { break; }
            let dedans = [lignes[i] with { texte: apres(lignes[i].texte, m.largeur) }];
            i++;
            var estVide = dedans[0].texte == "";
            while (i < lignes.length) {
                let t = lignes[i].texte;
                let estDessous = retrait(t) >= m.largeur;
                // Une ligne vide continue le point si la suite est encore sous lui ; une ligne à gauche, si rien ne les sépare.
                if (t.trim() == "") { estVide = true; }
                else if (!estDessous && (estVide || marqueDe(t) != null || commenceUnBloc(t))) { break; }
                else { estVide = false; }
                dedans.push(lignes[i] with { texte: if (estDessous) apres(t, m.largeur) else debut(t) });
                i++;
            }
            let contenu = blocs(dedans);
            let nombre = contenu.length;
            if (dedans.last().texte == "" && i < lignes.length && marqueDe(lignes[i].texte)?.signe == premiere.signe) { estAeree = true; }
            if (contenu.filter(b => b is Paragraphe).length > 1) { estAeree = true; }
            points.push(if (nombre == 0) [Bloc.Paragraphe("", lignes[depuis].numero)] else contenu);
        }
        faits.push(Bloc.Liste(premiere.depart, points, estAeree));
        return i;
    }

    private method(int) tableau(lignes: Ligne[], depuis: int, cotes: Cote[], faits: Bloc[]) {
        let rangees = [casesDe(lignes[depuis].texte)];
        if (rangees[0].length != cotes.length) {
            problemes.push(Probleme { fichier: fichier, ligne: lignes[depuis].numero,
                message: "ce tableau a ${rangees[0].length} titres pour ${cotes.length} colonnes ; un « | » dans une case s'écrit « \\| »" });
        }
        var i = depuis + 2;
        while (i < lignes.length && lignes[i].texte.contains('|')) {
            let cases = casesDe(lignes[i].texte);
            if (cases.length > cotes.length) {
                problemes.push(Probleme { fichier: fichier, ligne: lignes[i].numero, message: "cette rangée a ${cases.length} cases pour ${cotes.length} colonnes ; un « | » dans une case s'écrit « \\| »" });
            }
            rangees.push(cases);
            i++;
        }
        faits.push(Bloc.Tableau(cotes, rangees, lignes[depuis].numero));
        return i;
    }
}

method(Ligne[]) lignesDe(texte: string) {
    let lignes: Ligne[] = [];
    for (let i, t in texte.replace("\r\n", "\n").split('\n')) { lignes.push(Ligne { numero: i + 1, texte: t }); }
    return lignes;
}

// --- Reconnaître une ligne ---

// Le nombre d'espaces au début ; une tabulation en vaut une, comme dans ce que retire `apres`.
private method(int) retrait(t: string) {
    for (let i, c in t) { if (c != ' ' && c != '\t') { return i; } }
    return t.length;
}
private method(string) debut(t: string) { return t.substring(retrait(t)); }
private method(string) apres(t: string, largeur: int) { return if (t.length <= largeur) "" else t.substring(largeur); }

private method(string?) cloture(texte: string) {
    if (!texte.startsWith("```") && !texte.startsWith("~~~")) { return null; }
    var n = 3;
    while (n < texte.length && texte[n] == texte[0]) { n++; }
    return if (texte.substring(n).contains('`')) null else texte.substring(0, n);       // ```a``` sur une ligne n'est que du texte
}

private method(int?) niveauDeTitre(texte: string) {
    var n = 0;
    while (n < texte.length && texte[n] == '#') { n++; }
    return if (n >= 1 && n <= 6 && n < texte.length && texte[n] == ' ') n else null;
}

private method(string) sansDieses(texte: string) {
    var t = texte.trim();
    let garde = t;
    while (t.endsWith("#")) { t = t.substring(0, t.length - 1); }
    return if (t.endsWith(" ")) t.trim() else garde;            // « C# » garde le sien
}

private method(bool) estUnTrait(texte: string) {
    let signes = texte.filter(c => c != ' ');
    return signes.length >= 3 && (signes[0] == '-' || signes[0] == '*' || signes[0] == '_') && signes.all(c => c == signes[0]);
}

private method(bool) estDuHtml(texte: string) {
    return texte.length > 2 && texte[0] == '<' && (estUneLettre(texte[1]) || texte[1] == '/' && estUneLettre(texte[2])) && !texte.startsWith("<http");
}
private method(bool) estUneLettre(c: char) { return c >= 'a' && c <= 'z' || c >= 'A' && c <= 'Z'; }

// « - », « * », « + », « 3. » ou « 3) », suivi d'un espace.
private method(Marque?) marqueDe(ligne: string) {
    let avant = retrait(ligne);
    var i = avant;
    while (i < ligne.length && i < avant + 9 && ligne[i] >= '0' && ligne[i] <= '9') { i++; }
    if (i >= ligne.length) { return null; }
    let signe = ligne[i];
    let estNumero = i > avant;
    if (if (estNumero) signe != '.' && signe != ')' else signe != '-' && signe != '*' && signe != '+') { return null; }
    let depart = if (estNumero) ligne.substring(avant, i).toInt()! else -1;
    if (i + 1 == ligne.length) { return Marque { depart: depart, signe: signe, largeur: i + 2 }; }
    if (ligne[i + 1] != ' ') { return null; }
    let vide = retrait(ligne.substring(i + 1));
    return Marque { depart: depart, signe: signe, largeur: i + 1 + (if (vide > 4) 1 else vide) };       // au-delà, c'est du texte décalé exprès
}

// Ce qui arrête un paragraphe, même sans ligne vide.
private method(bool) commenceUnBloc(ligne: string) {
    let t = ligne.trim();
    if (t == "" || t.startsWith(">") || t.startsWith("<!--") || cloture(t) != null || niveauDeTitre(t) != null || estUnTrait(t)) { return true; }
    let m = marqueDe(ligne) ?? return false;
    return m.depart <= 1 && ligne.trim().length > 1;            // « 2026. » au début d'une ligne ne commence pas une liste
}

// La deuxième ligne d'un tableau : | --- | :---: | ---: |
private method(Cote[]?) cotesDe(ligne: string) {
    if (!ligne.contains('-') || !ligne.contains('|') || !ligne.all(c => c == '|' || c == '-' || c == ':' || c == ' ')) { return null; }
    let cotes: Cote[] = [];
    for (let t in casesDe(ligne)) {
        if (!t.contains('-')) { return null; }
        cotes.push(if (t.startsWith(":") && t.endsWith(":")) Cote.Centre else if (t.endsWith(":")) Cote.Droite else if (t.startsWith(":")) Cote.Gauche else Cote.Libre);
    }
    return cotes;
}

private method(string[]) casesDe(ligne: string) {
    var t = ligne.trim();
    if (t.startsWith("|")) { t = t.substring(1); }
    if (t.endsWith("|") && !t.endsWith("\\|")) { t = t.substring(0, t.length - 1); }
    let cases: string[] = [];
    var en_cours = "";
    for (let i, c in t) {
        if (c == '|' && (i == 0 || t[i - 1] != '\\')) { cases.push(en_cours.trim()); en_cours = ""; }
        else if (c == '|') { en_cours = en_cours.substring(0, en_cours.length - 1) + "|"; }
        else { en_cours += c; }
    }
    cases.push(en_cours.trim());
    return cases;
}

// --- Tests ---

private method(string) resume(blocs: Bloc[]) {
    return blocs.map(b => match (b) {
        Titre(n, t, _) => "h${n}(${t})";
        Paragraphe(t, _) => "p(${t.replace("\n", "/")})";
        Code(l, t) => "code ${l}(${t.replace("\n", "/")})";
        Liste(d, points, aeree) => "${if (d < 0) "ul" else "ol${d}"}${if (aeree) "+" else ""}(${points.map(p => resume(p)).join(" ; ")})";
        Tableau(cotes, rangees, _) => "table ${cotes.length}(${rangees.map(r => r.join("|")).join(" ; ")})";
        Citation(dedans) => "cite(${resume(dedans)})";
        Html(t) => "html(${t})";
        Trait => "hr";
        Pages => "pages";
    }).join(" ");
}

private method(string) lu(texte: string) {
    let problemes: Probleme[] = [];
    let r = resume(Decoupe { fichier: "x.md", problemes: problemes }.blocs(lignesDe(texte)));
    return r + problemes.map(p => " !${p}").join("");
}

test "reconnaît les titres et les paragraphes" {
    check(lu("# Un\n\nune ligne\n  puis deux\n## Deux ##\ntrois") == "h1(Un) p(une ligne/puis deux) h2(Deux) p(trois)");
    check(lu("#pas un titre\n\n# C#\n---\n* * *") == "p(#pas un titre) h1(C#) hr hr");
    check(lu("") == "" && lu("\r\n a\r\nb") == "p(a/b)");
}

test "garde le code tel quel" {
    check(lu("```gallop\nlet x = 1;\n\n  # non\n```\nfin") == "code gallop(let x = 1;//  # non) p(fin)");
    check(lu("~~~\n```\n~~~") == "code (```)");
    check(lu("- a\n\n  ```\n  b\n    c\n  ```") == "ul(p(a) code (b/  c))");
    check(lu("```\nseul") == "code (seul) !x.md:1 : ce code n'est jamais refermé par ```");
}

test "lit les listes, même l'une dans l'autre" {
    check(lu("- a\n- b\n  suite\n- c") == "ul(p(a) ; p(b/suite) ; p(c))");
    check(lu("1. a\n2. b\n\nfin") == "ol1(p(a) ; p(b)) p(fin)");
    check(lu("3) a\n   - b\n   - c\n4) d") == "ol3(p(a) ul(p(b) ; p(c)) ; p(d))");
    check(lu("- a\n\n- b") == "ul+(p(a) ; p(b))");
    check(lu("- a\n\n  b\n- c") == "ul+(p(a) p(b) ; p(c))");
    check(lu("texte\n- a\nlâche\n\nfin") == "p(texte) ul(p(a/lâche)) p(fin)");
    check(lu("En\n2026. Oui\n-5 degrés\n-") == "p(En/2026. Oui/-5 degrés/-)");
    check(lu("- a\n* b\n-") == "ul(p(a)) ul(p(b)) ul(p())");
}

test "lit les tableaux" {
    check(lu("| a | b |\n|---|--:|\n| `x \\| y` | 2 |\n\nfin") == "table 2(a|b ; `x | y`|2) p(fin)");
    check(lu("a | b\n:-: | -\n1 | 2") == "table 2(a|b ; 1|2)");
    check(lu("a | b\nc") == "p(a | b/c)");
    check(lu("|a|\n|-|\n|1|2|") == "table 1(a ; 1|2) !x.md:3 : cette rangée a 2 cases pour 1 colonnes ; un « | » dans une case s'écrit « \\| »");
}

test "lit le reste" {
    check(lu("> a\n>\n> - b\n\nc") == "cite(p(a) ul(p(b))) p(c)");
    check(lu("<!-- rien\nà voir -->\na\n<!-- b -->\nc") == "p(a) p(c)");
    check(lu("<video src=\"a.mp4\">\n</video>\n\n<https://a.fr>") == "html(<video src=\"a.mp4\">\n</video>) p(<https://a.fr>)");
    check(lu("[[pages]]") == "pages");
}
