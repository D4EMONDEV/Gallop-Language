// Lit le dossier d'un site : ses réglages, ses pages, et ce que devient chaque lien.
import couleurs;
import ecrivain;
import french;
import markdown;
import modele;
import paths;

let REGLAGES = "site.txt";
let MODELE = "modele.html";
let STYLE = "style.css";
let SORTIE = "site";                // le site fini, dans le dossier lui-même
private let TROP = 20_000;          // au-delà, ce n'est sûrement pas le dossier d'un site, mais celui de toute une vie

struct Probleme {
    fichier: string;
    ligne: int;         // 0 : le fichier entier
    message: string;

    method(string) toString() { return "${fichier}${if (ligne > 0) ":${ligne}" else ""} : ${message}"; }
}

class Page {
    let chemin: string;             // « voyage/rome.md », depuis le dossier du site
    let titre: string;
    let date: DateTime?;
    let resume: string;
    let texte: Markdown;

    method(string) sortie() { return "${withoutExtension(chemin)}.html"; }
    method(bool) aLAncre(ancre: string) { return texte.headings.any(h => h.anchor == ancre); }
}

struct Entree { titre: string; chemin: string; }

class Site {
    let dossier: string;
    let titre: string;
    let menu: Entree[];
    let dehors: string;             // où se trouve en ligne ce que les liens cherchent hors du dossier
    let langue: string;
    let couleur: string;
    let logo: string;               // l'image à côté du nom du site et sur l'onglet du navigateur ; vide, s'il n'en a pas
    let pages: Page[string];
    let fichiers: bool[string];     // tout le reste, copié tel quel
    let modele: string;
    let problemes: Probleme[];
    private var sortent: bool = false;

    // --- Une page entière ---

    method(string) montre(page: Page) {
        let ecrivain = Ecrivain {
            allowsHtml: true, estEnFrancais: langue == "fr", voisines: () => voisines(page), adresse: (adresse, ligne, estImage) => adresseDepuis(page, adresse, ligne)
        };
        let racine = retour(page.chemin);
        let contenu = ecrivain.write(page.texte);
        let grands = page.texte.headings.filter(h => h.level == 2);
        let sommaire = if (grands.length < 3) "" else grands.map(h => "<li><a href=\"#${propre(h.anchor)}\">${ecrivain.phrase(sansLiens(h.text), 0)}</a></li>").join("\n");
        let choix = menu.map(e => {
            let ici = if (e.chemin == page.chemin) " aria-current=\"page\"" else "";
            return "<a href=\"${lienVers(racine, e.chemin)}\"${ici}>${propre(e.titre)}</a>";
        }).join("\n");
        let image = propre(racine + enAdresse(logo));
        let date = if (let d = page.date) "<time datetime=\"${d.year}-${d.month.alignRight(2, '0')}-${d.day.alignRight(2, '0')}\">${d.longDate()}</time>" else "";
        return rempli(modele, [
            "titre": propre(if (page.titre == titre) titre else "${page.titre} · ${titre}"), "site": propre(titre), "langue": propre(langue), "couleur": propre(couleur),
            "icone": if (logo == "") "" else "<link rel=\"icon\" href=\"${image}\">", "logo": if (logo == "") "" else "<img src=\"${image}\" alt=\"\">",
            "racine": racine, "accueil": "${racine}index.html", "resume": propre(page.resume), "menu": choix, "date": date,
            "sommaire": if (sommaire == "") "" else "<nav class=\"sommaire\"><p>Sur cette page</p><ul>${sommaire}</ul></nav>", "contenu": contenu
        ]);
    }

    // Les pages du même dossier et de ceux qu'il contient : les plus récentes d'abord, puis celles qui n'ont pas de date.
    private method(string) voisines(page: Page) {
        let dossier = folderOf(page.chemin);
        let autres = pages.values().filter(p => p.chemin != page.chemin && (dossier == "" || p.chemin.startsWith("${dossier}/")));
        autres.sortBy(p => p.titre.toLower());
        autres.sortBy(p => if (let d = p.date) "${99999999 - d.year * 10000 - d.month * 100 - d.day}" else "x");
        let racine = retour(page.chemin);
        return "<ul class=\"pages\">${autres.map(p => {
            let date = if (let d = p.date) "<time>${d.longDate()}</time>" else "";
            let resume = if (p.resume == "") "" else "<p>${propre(p.resume)}</p>";
            return "<li><a href=\"${lienVers(racine, p.chemin)}\">${propre(p.titre)}</a>${date}${resume}</li>";
        }).join("\n")}</ul>";
    }

    private method(string) lienVers(racine: string, chemin: string) { return propre(racine + enAdresse("${withoutExtension(chemin)}.html")); }

    // --- Les liens ---

    // Un lien écrit vers « rome.md » mène à « rome.html ». Celui qui ne mène à rien est signalé.
    private method(string) adresseDepuis(page: Page, adresse: string, ligne: int) {
        let morceaux = adresse.split('#');
        let ancre = if (morceaux.length > 1) morceaux[1] else "";
        let suite = if (ancre == "") "" else "#${ancre}";
        let signale = (message: string) => { problemes.push(Probleme { fichier: page.chemin, ligne: ligne, message: message }); return adresse; };
        if (adresse == "") { return signale("ce lien est vide"); }
        if (morceaux[0] == "") { return if (page.aLAncre(ancre)) adresse else signale("aucun titre de cette page ne donne « ${adresse} »"); }
        if (estAilleurs(adresse)) { return adresse; }

        let cherche = morceaux[0].replace("%20", " ");
        let chemin = simplifie(if (cherche.startsWith("/")) cherche.substring(1) else joint(folderOf(page.chemin), cherche));
        if (chemin.startsWith("../") || chemin == "..") {
            if (dehors == "") {
                // Tous les liens de ce genre se corrigent d'un coup : un seul avis suffit.
                if (sortent) { return adresse; }
                sortent = true;
                return signale("« ${adresse} » sort du dossier du site ; « dehors : https://... » dans ${REGLAGES} dirait où trouver en ligne ce qui n'y est pas");
            }
            return enAdresse(ailleurs(dehors, chemin)) + suite;
        }
        let racine = retour(page.chemin);
        let voulue = pages[chemin] ?? pages[joint(chemin, "index.md")];
        if (voulue == null) {
            if (fichiers.contains(chemin)) { return racine + enAdresse(chemin) + suite; }
            return signale("« ${adresse} » n'existe pas");
        }
        if (ancre != "" && !voulue.aLAncre(ancre)) { return signale("aucun titre de « ${voulue.chemin} » ne donne « #${ancre} »"); }
        return racine + enAdresse(voulue.sortie()) + suite;
    }

    // Celle qui répond à cette adresse du site, « /voyage/rome.html » ou « / ».
    method(Page?) pageDe(adresse: string) {
        let chemin = adresse.substring(1);
        return pages.values().find(p => p.sortie() == (if (chemin == "" || chemin.endsWith("/")) "${chemin}index.html" else chemin));
    }
}

// --- Lire un site ---

exception SiteAbsent { message: string; }

private method(string[]) lignesDe(texte: string) { return texte.replace("\r\n", "\n").split('\n'); }

method(Site) lisSite(dossier: string) {
    let tous = listAllFiles(dossier) ?? throw SiteAbsent { message: "${dossier} n'est pas un dossier." };
    if (tous.length > TROP) { throw SiteAbsent { message: "${dossier} contient ${count(tous.length, "fichier")} : est-ce bien le dossier d'un site ?" }; }
    let problemes: Probleme[] = [];
    let pages: Page[string] = [];
    let fichiers: bool[string] = [];
    for (let entier in tous) {
        let chemin = entier.substring(dossier.length + 1);
        // Ce qui est caché ne fait pas partie du site, ni le site déjà fait.
        if (chemin.split('/').any(nom => nom.startsWith(".")) || chemin.startsWith("${SORTIE}/")) { continue; }
        if (chemin == REGLAGES || chemin == MODELE) { continue; }
        if (!chemin.endsWith(".md")) { fichiers[chemin] = true; continue; }
        let texte = readFile(entier) ?? continue;
        pages[chemin] = lisPage(chemin, texte, problemes);
    }
    let reglages = lisReglages(readFile("${dossier}/${REGLAGES}") ?? "", problemes);
    if (pages.length == 0) { throw SiteAbsent { message: "${dossier} ne contient aucun texte en .md ; « nouveau » crée un premier site." }; }
    if (!pages.contains("index.md")) { problemes.push(Probleme { fichier: "index.md", ligne: 0, message: "cette page manque : c'est elle qui s'ouvre d'abord" }); }
    let logo = reglages["logo"] ?? "";
    let aUnLogo = fichiers.contains(logo);
    if (logo != "" && !aUnLogo) { problemes.push(Probleme { fichier: REGLAGES, ligne: 0, message: "le logo « ${logo} » n'existe pas" }); }
    let titre = reglages["titre"] ?? pages["index.md"]?.titre ?? fileName(fullPath(dossier) ?? dossier);
    return Site {
        dossier: dossier, titre: titre, menu: lisMenu(reglages["menu"], pages, problemes), pages: pages, fichiers: fichiers, problemes: problemes,
        dehors: reglages["dehors"] ?? "", langue: reglages["langue"] ?? "fr", couleur: reglages["couleur"] ?? "#2e62d6",
        logo: if (aUnLogo) logo else "",
        modele: readFile("${dossier}/${MODELE}") ?? modeleDePage()
    };
}

let CONNUS = ["titre", "menu", "logo", "couleur", "langue", "dehors"];

// « titre : Mon voyage », une ligne par réglage.
private method(string[string]) lisReglages(texte: string, problemes: Probleme[]) {
    let lus: string[string] = [];
    for (let i, l in lignesDe(texte)) {
        if (l.trim() == "" || l.startsWith("#")) { continue; }
        let signale = (message: string) => { problemes.push(Probleme { fichier: REGLAGES, ligne: i + 1, message: message }); };
        let milieu = l.indexOf(":") ?? { signale("il faut « nom : valeur »"); continue; };
        let nom = l.substring(0, milieu).trim().toLower();
        if (!CONNUS.contains(nom)) { signale("« ${nom} » est inconnu ; les réglages sont ${CONNUS.join(", ")}"); continue; }
        lus[nom] = l.substring(milieu + 1).trim();
    }
    return lus;
}

// « index.md Accueil, rome.md » ; sans ce réglage, toutes les pages du dossier et l'entrée de ceux qu'il contient.
private method(Entree[]) lisMenu(voulu: string?, pages: Page[string], problemes: Probleme[]) {
    let menu: Entree[] = [];
    if (voulu != null) {
        for (let morceau in voulu.split(',').map(m => m.trim()).filter(m => m != "")) {
            let chemin = morceau.split(' ')[0];
            let page = pages[chemin];
            if (page == null) { problemes.push(Probleme { fichier: REGLAGES, ligne: 0, message: "le menu cite « ${chemin} », qui n'existe pas" }); continue; }
            let nom = morceau.substring(chemin.length).trim();
            menu.push(Entree { titre: if (nom == "") page.titre else nom, chemin: chemin });
        }
        return menu;
    }
    for (let p in pages.values()) {
        let niveau = p.chemin.split('/').length;
        if (niveau == 1 || niveau == 2 && fileName(p.chemin) == "index.md") { menu.push(Entree { titre: p.titre, chemin: p.chemin }); }
    }
    menu.sortBy(e => if (e.chemin == "index.md") "" else e.titre.toLower());
    return menu;
}

// Une page peut commencer par ses propres réglages, entre deux lignes « --- ».
private method(Page) lisPage(chemin: string, texte: string, problemes: Probleme[]) {
    let lignes = lignesDe(texte);
    var debut = 0;
    let dits: string[string] = [];
    if (lignes[0].trim() == "---" && let fin = lignes.slice(1).map(l => l.trim()).indexOf("---")) {
        for (let i, l in lignes.slice(1, fin + 1)) {
            let signale = (message: string) => { problemes.push(Probleme { fichier: chemin, ligne: i + 2, message: message }); };
            if (l.trim() == "") { continue; }
            let milieu = l.indexOf(":") ?? { signale("il faut « nom : valeur »"); continue; };
            let nom = l.substring(0, milieu).trim().toLower().replace("é", "e");
            let valeur = l.substring(milieu + 1).trim();
            if (!["titre", "date", "resume"].contains(nom)) { signale("« ${nom} » est inconnu ; une page a un titre, une date et un résumé"); continue; }
            if (nom == "date" && valeur.toDate() == null) { signale("« ${valeur} » n'est pas une date ; écrivez-la comme 2026-12-25"); }
            dits[nom] = valeur;
        }
        debut = fin + 2;
    }
    let lu = parseMarkdown(lignes.slice(debut).join("\n"), debut + 1);
    for (let p in lu.problems) { problemes.push(Probleme { fichier: chemin, ligne: p.line, message: p.message }); }
    let premier = if (lu.headings.length > 0) plainText(lu.headings[0].text) else null;
    return Page {
        chemin: chemin, titre: dits["titre"] ?? premier ?? withoutExtension(fileName(chemin)), date: dits["date"]?.toDate(), resume: dits["resume"] ?? "", texte: lu
    };
}

// --- Mettre en page ---

private method(string) sansLiens(texte: string) { return if (texte.contains("](")) plainText(texte) else texte; }

// Remplace chaque {{nom}} du modèle, en une seule fois : un texte qui en contient un n'est pas touché.
private method(string) rempli(modele: string, valeurs: string[string]) {
    let morceaux = modele.split("{{");
    var sortie = morceaux[0];
    for (let m in morceaux.slice(1)) {
        let fin = m.indexOf("}}");
        let valeur = if (fin == null) null else valeurs[m.substring(0, fin).trim()];
        sortie += if (valeur == null) "{{${m}" else valeur + m.substring(fin! + 2);
    }
    return sortie;
}

// --- Chemins et adresses ---

private method(bool) estAilleurs(adresse: string) {
    let k = adresse.indexOf(":") ?? return adresse.startsWith("//");
    return !adresse.substring(0, k).contains('/');                  // https:, mailto:, tel:...
}

private method(string) joint(dossier: string, chemin: string) { return if (dossier == "") chemin else "${dossier}/${chemin}"; }

// « voyage/../photos/./a.png » devient « photos/a.png ». Ce qui dépasse reste devant : « ../a ».
private method(string) simplifie(chemin: string) {
    let gardes: string[] = [];
    for (let nom in chemin.split('/')) {
        if (nom == "" || nom == ".") { continue; }
        if (nom == ".." && gardes.length > 0 && gardes.last() != "..") { gardes.pop(); } else { gardes.push(nom); }
    }
    return gardes.join("/");
}

// Le même chemin, à partir d'une adresse en ligne qui finit par « / ».
private method(string) ailleurs(base: string, chemin: string) {
    var debut = if (base.endsWith("/")) base.substring(0, base.length - 1) else base;
    var reste = chemin;
    while (reste.startsWith("../")) { debut = folderOf(debut); reste = reste.substring(3); }
    return "${debut}/${reste}";
}

// Remonte au dossier du site depuis cette page : « ../ » pour « voyage/rome.md ».
private method(string) retour(chemin: string) { return chemin.split('/').slice(1).map(n => "../").join(""); }

method(string) enAdresse(chemin: string) { return chemin.replace("%", "%25").replace(" ", "%20").replace("#", "%23").replace("?", "%3F"); }

// --- Tests ---

private method(Site) essai(fichiers: string[string]) {
    let d = createTempFolder()!;
    for (let chemin, texte in fichiers) { createFolder(folderOf("${d}/${chemin}")); writeFile("${d}/${chemin}", texte); }
    return lisSite(d);
}

// Ce qui est entre <main> et </main>.
private method(string) corps(site: Site, chemin: string) {
    let html = site.montre(site.pages[chemin]!);
    return html.substring(html.indexOf("<main>")! + 6, html.indexOf("</main>")!).trim();
}

test "transforme les liens, et signale ceux qui sont cassés" {
    let s = essai([
        "index.md": "[a](voyage/rome.md#jour-2) [b](voyage/) [c](images/a%20b.png) [d](https://x.fr/y#z) [e](#rien) [f](absent.md) [g](voyage/rome.md#non)",
        "voyage/index.md": "[a](../index.md)\n[b](rome.md) [c](/images/a b.png) [d](mailto:a@b.fr)", "voyage/rome.md": "# Rome\n## Jour 1\n## Jour 2\n[a](#jour-1)", "images/a b.png": "x"
    ]);
    check(corps(s, "index.md") == "<p><a href=\"voyage/rome.html#jour-2\">a</a> <a href=\"voyage/index.html\">b</a> <a href=\"images/a%20b.png\">c</a> "
        + "<a href=\"https://x.fr/y#z\">d</a> <a href=\"#rien\">e</a> <a href=\"absent.md\">f</a> <a href=\"voyage/rome.md#non\">g</a></p>");
    check(s.problemes.map(p => "${p}") == [
        "index.md:1 : aucun titre de cette page ne donne « #rien »", "index.md:1 : « absent.md » n'existe pas", "index.md:1 : aucun titre de « voyage/rome.md » ne donne « #non »"
    ]);
    check(corps(s, "voyage/index.md") == "<p><a href=\"../index.html\">a</a>\n<a href=\"../voyage/rome.html\">b</a> <a href=\"../images/a%20b.png\">c</a> <a href=\"mailto:a@b.fr\">d</a></p>");
    corps(s, "voyage/rome.md");
    check(s.problemes.length == 3);
}

test "sait où trouver ce qui est hors du dossier" {
    let sans = essai(["index.md": "\n[a](../x.md) [b](../y.md)"]);
    corps(sans, "index.md");
    check(sans.problemes.length == 1 && sans.problemes[0].ligne == 2 && sans.problemes[0].message.startsWith("« ../x.md » sort"));
    let avec = essai(["index.md": "[a](../x.md#y) ![b](a/../../z z.png)", "site.txt": "dehors : https://x.fr/depot/docs/"]);
    check(corps(avec, "index.md") == "<p><a href=\"https://x.fr/depot/x.md#y\">a</a> <img src=\"https://x.fr/depot/z%20z.png\" alt=\"b\" loading=\"lazy\"></p>");
    check(avec.problemes.length == 0);
}

test "lit les réglages du site et des pages" {
    let s = essai([
        "site.txt": "# note\ntitre : Chez **Zoé** : oui\nmenu : b.md Le B, absent.md, index.md\ncouleur: red\ntaille : 3\nquoi",
        "index.md": "---\ntitre : Accueil\ndate : hier\nauteur : Zoé\n---\n# Bonjour", "b.md": "---\nDate : 2026-12-05\nRésumé : court\n---\ntexte", "c.md": "---\nun trait"
    ]);
    check(s.titre == "Chez **Zoé** : oui" && s.couleur == "red" && s.menu.map(e => "${e.titre}>${e.chemin}") == ["Le B>b.md", "Accueil>index.md"]);
    check(s.pages["b.md"]!.titre == "b" && s.pages["b.md"]!.date == date(2026, 12, 5) && s.pages["b.md"]!.resume == "court");
    check(s.problemes.map(p => "${p}") == [
        "index.md:3 : « hier » n'est pas une date ; écrivez-la comme 2026-12-25", "index.md:4 : « auteur » est inconnu ; une page a un titre, une date et un résumé",
        "site.txt:5 : « taille » est inconnu ; les réglages sont titre, menu, logo, couleur, langue, dehors", "site.txt:6 : il faut « nom : valeur »", "site.txt : le menu cite « absent.md », qui n'existe pas"
    ]);
    check(corps(s, "c.md") == "<hr>\n<p>un trait</p>");
}

test "fait un menu et la liste des pages" {
    let s = essai([
        "index.md": "# Moi", "zoo.md": "# Zoo", "avion.md": "# Avion", "j/index.md": "# Journal\n[[pages]]", "j/a.md": "---\ndate: 2026-01-02\n---\n# Vieux",
        "j/b.md": "---\ndate: 2026-11-02\nrésumé: a < b\n---\n# Neuf", "j/c.md": "# Sans date", ".cache/x.md": "# Non", "site/x.md": "# Non plus"
    ]);
    check(s.menu.map(e => e.titre) == ["Moi", "Avion", "Journal", "Zoo"] && s.pages.length == 7);
    let liste = corps(s, "j/index.md");
    check(liste.contains("<li><a href=\"../j/b.html\">Neuf</a><time>2 novembre 2026</time><p>a &lt; b</p></li>\n<li><a href=\"../j/a.html\">Vieux</a><time>2 janvier 2026</time></li>\n<li><a href=\"../j/c.html\">Sans date</a></li></ul>"));
}

test "montre le logo du site" {
    let modele = "{{icone}}|{{logo}}";
    let avec = essai(["index.md": "# A", "b/c.md": "# C", "mon logo.png": "x", "site.txt": "logo : mon logo.png", "modele.html": modele]);
    check(avec.montre(avec.pages["b/c.md"]!) == "<link rel=\"icon\" href=\"../mon%20logo.png\">|<img src=\"../mon%20logo.png\" alt=\"\">" && avec.problemes.length == 0);
    let sans = essai(["index.md": "# A", "site.txt": "logo : absent.png", "modele.html": modele]);
    check(sans.montre(sans.pages["index.md"]!) == "|" && sans.problemes.map(p => "${p}") == ["site.txt : le logo « absent.png » n'existe pas"]);
}

test "se sert du modèle du site" {
    let s = essai(["index.md": "# A {{titre}}\n## B\n## C\n## [D](index.md)", "modele.html": "{{titre}}|{{ racine }}|{{inconnu}}|{{sommaire}}|{{"]);
    check(s.montre(s.pages["index.md"]!) == "A {{titre}}||{{inconnu}}|<nav class=\"sommaire\"><p>Sur cette page</p><ul><li><a href=\"#b\">B</a></li>\n<li><a href=\"#c\">C</a></li>\n<li><a href=\"#d\">D</a></li></ul></nav>|{{");
    check(essai(["index.md": "- a\n  b\n\n3. c"]).pages["index.md"]!.titre == "index");
}

test "met en page les listes et les tableaux" {
    check(corps(essai(["index.md": "0. a\n1. b\n\n- c\n\n- d"]), "index.md") == "<ol start=\"0\">\n<li>a</li>\n<li>b</li>\n</ol>\n<ul>\n<li><p>c</p></li>\n<li><p>d</p></li>\n</ul>");
    check(corps(essai(["index.md": "|a|b|\n|-|-:|\n|1|\n"]), "index.md")
        == "<div class=\"tableau\"><table>\n<thead><tr><th>a</th><th class=\"droite\">b</th></tr></thead>\n<tbody>\n<tr><td>1</td><td class=\"droite\"></td></tr>\n</tbody>\n</table></div>");
}

test "simplifie les chemins" {
    check(simplifie("a/./b//../c") == "a/c" && simplifie("../../a") == "../../a" && simplifie("a/..") == "");
    check(retour("a.md") == "" && retour("a/b/c.md") == "../../");
}
