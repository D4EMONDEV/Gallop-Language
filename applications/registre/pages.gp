// Les pages du registre, pour un navigateur. Tout ce qui vient d'un paquet passe par propre() ou par le paquet markdown, qui n'en gardent aucune balise.
import french;
import gallop.project;
import magasin;
import markdown;
import site.couleurs;

private let DEPOT = "https://github.com/D4EMONDEV/Gallop-Language";
private let SITE = "https://d4emondev.github.io/Gallop-Language/";

method(string) page(titre: string, contenu: string, resume: string) {
    return """
        <!doctype html>
        <html lang="fr">
        <head>
        <meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <title>${propre(titre)}</title>
        <meta name="description" content="${propre(resume)}">
        <link rel="stylesheet" href="/-/style.css">
        <link rel="icon" href="/-/logo.png">
        </head>
        <body>
        <header>
        <a class="site" href="/"><img src="/-/logo.png" alt="">Paquets Gallop</a>
        <nav><a href="/-/aide">Aide</a> <a href="${DEPOT}" title="Le code de Gallop, sur GitHub">Gallop</a> <a href="${SITE}" title="Le site de Gallop : le guide et la référence">Site</a></nav>
        </header>
        <main>
        ${contenu}
        </main>
        </body>
        </html>

        """;
}

method(string) pageCatalogue(paquets: Publiee[], mot: string) {
    var lignes = "";
    for (let p in paquets) {
        lignes += "<li><a href=\"/${p.paquet}\">${p.paquet}</a> <span class=\"pale\">${p.version}</span><p>${propre(p.description)}</p></li>\n";
    }
    let titre = if (mot != "") "${count(paquets.length, "paquet")} pour « ${propre(mot)} »" else count(paquets.length, "paquet");
    let liste = if (paquets.length > 0) "<ul class=\"paquets\">\n${lignes}</ul>"
        else if (mot != "") "<p>Aucun paquet ne parle de cela. <a href=\"/\">Voir tous les paquets</a></p>" else "<p>Le registre est encore vide.</p>";
    return page("Paquets Gallop", """
        <h1>Les paquets de Gallop</h1>
        <p>Du code déjà écrit, à ajouter à un projet avec <code>gallop add</code>.</p>
        <form action="/" role="search">
        <input type="search" name="q" value="${propre(mot)}" placeholder="Chercher un paquet" aria-label="Chercher un paquet">
        <button>Chercher</button>
        </form>
        <h2>${titre}</h2>
        ${liste}
        """, "Les paquets du langage Gallop, à ajouter à un projet avec gallop add.");
}

// Un nombre d'octets, pour quelqu'un.
private method(string) poids(octets: int) { return bytes(octets); }

private method(string) enTete(v: Publiee) {
    return "<h1><a href=\"/${v.paquet}\">${v.paquet}</a> <span class=\"pale\">${v.version}</span></h1>";
}

method(string) pagePaquet(v: Publiee, versions: Publiee[], presentation: string) {
    let ici = "/${v.paquet}/${v.version}";
    let recente = versions.find(a => a.etat == Etat.Visible);
    let alerte = if (v.etat == Etat.Masquee) "<p class=\"alerte\">L'auteur de ce paquet ne conseille plus cette version. Elle reste là pour ceux qui s'en servent déjà.</p>\n"
        else if (recente != null && recente.version != v.version) "<p class=\"alerte\">Une version plus récente existe : <a href=\"/${v.paquet}\">${recente.version}</a>.</p>\n" else "";
    let ajout = "gallop add ${v.paquet}${if (recente?.version == v.version) "" else " ${v.version}"}";
    var besoins = "";
    for (let nom, version in v.paquets()) { besoins += "<li><a href=\"/${propre(nom)}\">${propre(nom)}</a> <span class=\"pale\">${propre(version)}</span></li>"; }
    var liste = "";
    for (let a in versions) {
        let titre = if (a.version == v.version) "<strong>${a.version}</strong>" else "<a href=\"/${a.paquet}/${a.version}\">${a.version}</a>";
        liste += "<li>${titre} <span class=\"pale\">${a.date.longDate()}${if (a.etat == Etat.Masquee) ", déconseillée" else ""}</span></li>";
    }
    return page("${v.paquet} — Paquets Gallop", """
        ${enTete(v)}
        <p class="resume">${propre(v.description)}</p>
        ${alerte}<div class="paquet">
        <article>
        ${lisMoi(v, presentation)}
        </article>
        <aside>
        <h2>Ajouter</h2>
        <pre><code>${ajout}</code></pre>
        <p class="pale">Puis, dans le programme :</p>
        <pre><code>${enCouleurs("gallop", "import ${wordOf(v.paquet)};")}</code></pre>
        <h2>Cette version</h2>
        <dl>
        <dt>Auteur</dt><dd>${propre(v.auteur)}</dd>
        <dt>Publiée le</dt><dd>${v.date.longDate()}</dd>
        <dt>Licence</dt><dd>${if (v.licence == "") "non précisée" else propre(v.licence)}</dd>
        <dt>Taille</dt><dd>${poids(v.taille)}</dd>
        <dt>Contenu</dt><dd><a href="${ici}/fichiers">voir les fichiers</a>, ou <a href="/files/${v.paquet}-${v.version}.zip">l'archive</a></dd>
        <dt>SHA-256</dt><dd><code>${v.empreinte}</code></dd>
        </dl>
        ${if (besoins == "") "" else "<h2>A besoin de</h2>\n<ul>${besoins}</ul>\n"}<h2>Versions</h2>
        <ul>${liste}</ul>
        </aside>
        </div>
        """, v.description);
}

method(string) pageFichiers(v: Publiee, fichiers: string[], dossier: string) {
    var lignes = "";
    let tries = fichiers.copy();
    tries.sort();
    for (let f in tries) {
        lignes += "<tr><td><a href=\"${adresseDe(v, "fichiers", f)}\">${propre(f)}</a></td><td class=\"droite pale\">${poids(fileSize("${dossier}/${f}") ?? 0)}</td></tr>\n";
    }
    return page("Fichiers de ${v.paquet} ${v.version}", "${enTete(v)}\n<p><a href=\"/${v.paquet}/${v.version}\">Présentation</a></p>\n<table>\n${lignes}</table>", v.description);
}

private let PLUS_LONG = 400_000;        // au-delà, un navigateur peine à montrer un texte en couleurs

method(string) pageFichier(v: Publiee, nom: string, place: string) {
    let brut = adresseDe(v, "brut", nom);
    let taille = fileSize(place) ?? 0;
    let texte = if (taille > PLUS_LONG) null else readBytes(place)?.toText();
    let estImage = [".png", ".jpg", ".jpeg", ".gif", ".webp", ".svg"].any(fin => nom.toLower().endsWith(fin));
    let contenu = if (estImage) "<p><img src=\"${brut}\" alt=\"\"></p>"
        else if (texte == null) "<p>Ce fichier de ${poids(taille)} ne se montre pas ici : <a href=\"${brut}\" download>le télécharger</a>.</p>"
        else "<pre class=\"fichier\"><code>${enCouleurs(if (nom.endsWith(".gp")) "gallop" else "", texte)}</code></pre>";
    return page("${nom} — ${v.paquet} ${v.version}", """
        ${enTete(v)}
        <p><a href="/${v.paquet}/${v.version}">Présentation</a> / <a href="/${v.paquet}/${v.version}/fichiers">Fichiers</a> / ${propre(nom)} · <a href="${brut}">brut</a></p>
        ${contenu}
        """, v.description);
}

// L'adresse d'un fichier de ce paquet : « fichiers » le montre dans une page, « brut » le donne tel quel.
private method(string) adresseDe(v: Publiee, facon: string, fichier: string) {
    return "/${v.paquet}/${v.version}/${facon}/${fichier.split('/').map(p => urlEncode(p)).join("/")}";
}

// --- La présentation d'un paquet, son README.md -------------------------------------

private class Lecteur extends HtmlWriter {
    let version: Publiee;

    // Un lien vers un autre fichier du paquet mène à la page de ce fichier. Une image d'un autre site n'est pas montrée : ce site saurait qui lit cette page.
    override method(string?) address(link: string, line: int, isImage: bool) {
        if (link.startsWith("#")) { return super.address(link, line, isImage); }
        if (link.contains(":") || link.startsWith("//")) { return if (isImage) null else super.address(link, line, isImage); }
        let diese = link.indexOf('#') ?? link.length;
        let parties: string[] = [];
        for (let p in link.substring(0, diese).split('?')[0].split('/')) {
            if (p == "..") { if (parties.length == 0) { return null; } parties.pop(); }
            else if (p != "" && p != ".") { parties.push(p); }
        }
        if (parties.length == 0) { return null; }
        return adresseDe(version, if (isImage) "brut" else "fichiers", parties.join("/").replace("%20", " "));
    }

    override method(string) code(language: string, text: string) { return "<pre><code>${enCouleurs(language, text)}</code></pre>"; }

    // La feuille de style ne permet pas « style= » : ces colonnes ont une classe.
    override method(string) table(sides: Side[], rows: string[][], line: int) {
        let html = super.table(sides, rows, line);
        return "<div class=\"tableau\">${html.replace(" style=\"text-align:left\"", "").replace("style=\"text-align:right\"", "class=\"droite\"").replace("style=\"text-align:center\"", "class=\"centre\"")}</div>";
    }
}

private method(string) lisMoi(v: Publiee, texte: string) {
    // Le nom du paquet est déjà en haut de la page.
    let lignes = texte.trim().split('\n');
    let utile = if (lignes[0].startsWith("# ")) lignes.slice(1).join("\n") else texte;
    return if (utile.trim() == "") "<p class=\"pale\">Ce paquet n'a pas de README.md pour le présenter.</p>" else Lecteur { version: v }.write(parseMarkdown(utile));
}

// --- L'aide -------------------------------------------------------------------------

private let AIDE = """
    # Aide

    ## Se servir d'un paquet

    ```bash
    gallop search tableaux        # les paquets qui parlent de ce mot
    gallop add maths              # la plus récente version de maths
    gallop add maths 1.0.0        # cette version-là ; « gallop search maths » les montre toutes
    gallop update                 # passe aux versions plus récentes qui conviennent
    ```

    `gallop.toml` retient alors `maths = "1.0.0"`, sous `[packages]`. `gallop.lock` garde l'empreinte SHA-256 de son archive : tous ceux qui travaillent sur ce projet auront
    exactement les mêmes fichiers.

    ## Publier un paquet

    Le registre fonctionne sur invitation : la personne qui s'en occupe donne une clé à chaque auteur.

    ```bash
    gallop login                  # une seule fois : demande la clé
    gallop publish 1.0.0          # lance les tests, pose l'étiquette git et envoie cette version
    ```

    - `gallop.toml` contient `name`, `version`, `description`, et de préférence `license`. Le nom est fait de lettres de a à z, de chiffres et de « - ».
    - Le fichier qui porte ce nom est celui que lit `import` : `mon_outil.gp` pour `mon-outil`.
    - S'il est rangé en plusieurs fichiers, `shows = ["scene", "outils.texte"]`, dans `gallop.toml`, les donne tous par le même `import`.
    - Un paquet du registre ne dépend que d'autres paquets du registre.
    - `README.md` présente le paquet sur sa page. Les images du paquet y sont montrées, pas celles d'autres sites.
    - L'archive contient ce que git retient sous l'étiquette de la version, 10 Mo au plus. `.gitattributes` peut en écarter des fichiers : `essais export-ignore`.
    - **Une version publiée ne change jamais**, et les anciennes restent. Pour corriger, publiez la suivante.

    ## Avoir confiance

    Un paquet est le code de quelqu'un d'autre, et le registre ne le relit pas. Chaque page montre les fichiers tels que `gallop add` les télécharge : lisez-les si vous avez un doute.

    """;

method(string) pageAide() { return page("Aide — Paquets Gallop", "<article>\n${AideWriter { }.write(parseMarkdown(AIDE))}\n</article>", "Ajouter et publier des paquets Gallop."); }

private class AideWriter extends HtmlWriter {
    override method(string) code(language: string, text: string) { return "<pre><code>${enCouleurs(language, text)}</code></pre>"; }
}

// --- Tests --------------------------------------------------------------------------

private method(Publiee) exemple() {
    return Publiee { paquet: "mon-outil", version: "1.0.0", description: "Un <marteau> & \"co\"", licence: "", besoins: "{\"maths\": \"1.0.0\"}", empreinte: "ab", taille: 1234,
        date: date(2026, 12, 28), etat: Etat.Visible, auteur: "Zoé <b>" };
}

test "la présentation ne fait rien sortir du paquet" {
    let lis = (t: string) => lisMoi(exemple(), t);
    check(lis("# Mon outil\n\nBonjour") == "<p>Bonjour</p>" && lis("Bonjour") == "<p>Bonjour</p>" && lis("# Mon outil").contains("pas de README"));
    check(lis("[a](docs/un deux.md#x)") == "<p><a href=\"/mon-outil/1.0.0/fichiers/docs/un%20deux.md\">a</a></p>" || lis("[a](docs/un.md#x)").contains("/fichiers/docs/un.md\""));
    check(lis("![a](./images/a.png)").contains("<img src=\"/mon-outil/1.0.0/brut/images/a.png\""));
    check(!lis("![a](https://espion.fr/a.png)").contains("<img") && !lis("![a](//espion.fr/a.png)").contains("<img") && !lis("![a](data:image/png;base64,AA)").contains("<img"));
    check(!lis("[a](../../secret)").contains("href") && !lis("[a](javascript:alert(1))").contains("href"));
    check(lis("[a](https://exemple.fr/b)").contains("href=\"https://exemple.fr/b\""));
    check(!lis("<script>alert(1)</script>\n\n<img src=x onerror=y>").contains("<s") && !lis("a <img src=x onerror=y>").contains("<img"));
}

test "rien de ce que dit un paquet ne devient une balise" {
    let v = exemple();
    let html = pagePaquet(v, [v], "# x") + pageCatalogue([v], "<i>\"") + page("<i>", "", "<i>") + pageFichiers(v, ["a<i>.gp"], "/rien");
    check(!html.contains("<marteau>") && !html.contains("<b>") && !html.contains("<i>") && html.contains("Un &lt;marteau&gt; &amp; &quot;co&quot;"));
    check(html.contains("gallop add mon-outil</code>") && html.contains("import</span> mon_outil;") && html.contains("href=\"/maths\""));
    let vieille = v with { version: "0.9.0" };
    check(pagePaquet(vieille, [v, vieille], "").contains("gallop add mon-outil 0.9.0</code>") && pagePaquet(vieille, [v, vieille], "").contains("Une version plus récente existe"));
}
