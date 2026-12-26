// Lit le dossier d'un site : ses réglages, ses pages, et ce que devient chaque lien.
import blocs;
import couleurs;
import enligne;
import french;
import modele;
import paths;

let REGLAGES = "site.txt";
let MODELE = "modele.html";
let STYLE = "style.css";
let SORTIE = "site";                // le site fini, dans le dossier lui-même
private let TROP = 20_000;          // au-delà, ce n'est sûrement pas le dossier d'un site, mais celui de toute une vie

class Page {
    let chemin: string;             // « voyage/rome.md », depuis le dossier du site
    let titre: string;
    let date: DateTime?;
    let resume: string;
    let blocs: Bloc[];
    let ancres: string[];           // celle de chaque titre, dans l'ordre

    method(string) sortie() { return "${withoutExtension(chemin)}.html"; }
}

struct Entree { titre: string; chemin: string; }

class Site {
    let dossier: string;
    let titre: string;
    let menu: Entree[];
    let dehors: string;             // où se trouve en ligne ce que les liens cherchent hors du dossier
    let langue: string;
    let couleur: string;
    let pages: Page[string];
    let fichiers: bool[string];     // tout le reste, copié tel quel
    let modele: string;
    let problemes: Probleme[];
    private var sortent: bool = false;

    // --- Une page entière ---

    method(string) montre(page: Page) {
        let phrase = Phrase { estEnFrancais: langue == "fr", adresse: (adresse, ligne, estImage) => adresseDepuis(page, adresse, ligne) };
        let racine = retour(page.chemin);
        let titres: Titre[] = [];
        let contenu = Rendu { phrase: phrase, ancres: page.ancres, titres: titres, voisines: () => voisines(page) }.enHtml(page.blocs);
        let grands = titres.filter(t => t.niveau == 2);
        let sommaire = if (grands.length < 3) "" else grands.map(t => "<li><a href=\"#${propre(t.ancre)}\">${phrase.enHtml(sansLiens(t.texte), 0)}</a></li>").join("\n");
        let choix = menu.map(e => {
            let ici = if (e.chemin == page.chemin) " aria-current=\"page\"" else "";
            return "<a href=\"${lienVers(racine, e.chemin)}\"${ici}>${propre(e.titre)}</a>";
        }).join("\n");
        let date = if (let d = page.date) "<time datetime=\"${d.year}-${d.month.alignRight(2, '0')}-${d.day.alignRight(2, '0')}\">${d.longDate()}</time>" else "";
        return rempli(modele, [
            "titre": propre(if (page.titre == titre) titre else "${page.titre} · ${titre}"), "site": propre(titre), "langue": propre(langue), "couleur": propre(couleur),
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
        if (morceaux[0] == "") { return if (page.ancres.contains(ancre)) adresse else signale("aucun titre de cette page ne donne « ${adresse} »"); }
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
        if (ancre != "" && !voulue.ancres.contains(ancre)) { return signale("aucun titre de « ${voulue.chemin} » ne donne « #${ancre} »"); }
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
    let titre = reglages["titre"] ?? pages["index.md"]?.titre ?? fileName(fullPath(dossier) ?? dossier);
    return Site {
        dossier: dossier, titre: titre, menu: lisMenu(reglages["menu"], pages, problemes), pages: pages, fichiers: fichiers, problemes: problemes,
        dehors: reglages["dehors"] ?? "", langue: reglages["langue"] ?? "fr", couleur: reglages["couleur"] ?? "#2e62d6",
        modele: readFile("${dossier}/${MODELE}") ?? PAGE
    };
}

let CONNUS = ["titre", "menu", "dehors", "langue", "couleur"];

// « titre : Mon voyage », une ligne par réglage.
private method(string[string]) lisReglages(texte: string, problemes: Probleme[]) {
    let lus: string[string] = [];
    for (let l in lignesDe(texte)) {
        if (l.texte.trim() == "" || l.texte.startsWith("#")) { continue; }
        let signale = (message: string) => { problemes.push(Probleme { fichier: REGLAGES, ligne: l.numero, message: message }); };
        let milieu = l.texte.indexOf(":");
        if (milieu == null) { signale("il faut « nom : valeur »"); continue; }
        let nom = l.texte.substring(0, milieu).trim().toLower();
        if (!CONNUS.contains(nom)) { signale("« ${nom} » est inconnu ; les réglages sont ${CONNUS.join(", ")}"); continue; }
        lus[nom] = l.texte.substring(milieu + 1).trim();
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
    var lignes = lignesDe(texte);
    let dits: string[string] = [];
    if (lignes[0].texte.trim() == "---" && let fin = lignes.slice(1).map(l => l.texte.trim()).indexOf("---")) {
        for (let l in lignes.slice(1, fin + 1)) {
            let signale = (message: string) => { problemes.push(Probleme { fichier: chemin, ligne: l.numero, message: message }); };
            if (l.texte.trim() == "") { continue; }
            let milieu = l.texte.indexOf(":");
            if (milieu == null) { signale("il faut « nom : valeur »"); continue; }
            let nom = l.texte.substring(0, milieu).trim().toLower().replace("é", "e");
            let valeur = l.texte.substring(milieu + 1).trim();
            if (!["titre", "date", "resume"].contains(nom)) { signale("« ${nom} » est inconnu ; une page a un titre, une date et un résumé"); continue; }
            if (nom == "date" && valeur.toDate() == null) { signale("« ${valeur} » n'est pas une date ; écrivez-la comme 2026-12-25"); }
            dits[nom] = valeur;
        }
        lignes = lignes.slice(fin + 2);
    }
    let blocs = Decoupe { fichier: chemin, problemes: problemes }.blocs(lignes);
    let ancres: string[] = [];
    var premier: string? = null;
    for (let texte in titresDans(blocs)) {
        premier ??= sansMarques(texte);
        ancres.push(ancreDe(texte, ancres));
    }
    return Page {
        chemin: chemin, titre: dits["titre"] ?? premier ?? withoutExtension(fileName(chemin)), date: dits["date"]?.toDate(), resume: dits["resume"] ?? "",
        blocs: blocs, ancres: ancres
    };
}

private method(string[]) titresDans(blocs: Bloc[]) {
    return blocs.map(b => match (b) {
        Titre(_, texte, _) => [texte];
        Citation(dedans) => titresDans(dedans);
        Liste(_, points, _) => points.map(p => titresDans(p)).flatten();
        else => [];
    }).flatten();
}

// La même que sur GitHub : « 7. Rien : null » donne « 7-rien--null ».
private method(string) ancreDe(texte: string, prises: string[]) {
    let base = sansMarques(texte).toLower().filter(c => c == ' ' || c == '-' || estDansUnMot(c)).replace(" ", "-");
    var ancre = base;
    var n = 0;
    while (prises.contains(ancre)) { n++; ancre = "${base}-${n}"; }
    return ancre;
}

// --- Mettre en page ---

struct Titre { niveau: int; texte: string; ancre: string; }

private class Rendu {
    let phrase: Phrase;
    let ancres: string[];
    let titres: Titre[];
    let voisines: () => string;

    method(string) enHtml(blocs: Bloc[]) { return blocs.map(b => bloc(b)).join("\n"); }

    private method(string) bloc(b: Bloc) {
        return match (b) {
            Titre(niveau, texte, ligne) => titre(niveau, texte, ligne);
            Paragraphe(texte, ligne) => "<p>${phrase.enHtml(texte, ligne)}</p>";
            Code(langue, texte) => "<pre><code>${enCouleurs(langue, texte)}</code></pre>";
            Liste(depart, points, estAeree) => liste(depart, points, estAeree);
            Tableau(cotes, rangees, ligne) => tableau(cotes, rangees, ligne);
            Citation(dedans) => "<blockquote>\n${enHtml(dedans)}\n</blockquote>";
            Html(texte) => texte;
            Trait => "<hr>";
            Pages => voisines();
        };
    }

    private method(string) titre(niveau: int, texte: string, ligne: int) {
        let ancre = ancres[titres.length];
        titres.push(Titre { niveau: niveau, texte: texte, ancre: ancre });
        return "<h${niveau} id=\"${propre(ancre)}\">${phrase.enHtml(texte, ligne)}<a class=\"ancre\" href=\"#${propre(ancre)}\" aria-label=\"Lien vers ce titre\">#</a></h${niveau}>";
    }

    private method(string) liste(depart: int, points: Bloc[][], estAeree: bool) {
        let balise = if (depart < 0) "ul" else "ol";
        let debut = if (depart > 1 || depart == 0) " start=\"${depart}\"" else "";
        return "<${balise}${debut}>\n${points.map(p => "<li>${if (estAeree) enHtml(p) else serre(p)}</li>").join("\n")}\n</${balise}>";
    }

    // Dans une liste serrée, un point n'est pas un paragraphe.
    private method(string) serre(point: Bloc[]) {
        return point.map(b => match (b) { Paragraphe(texte, ligne) => phrase.enHtml(texte, ligne); else => bloc(b); }).join("\n");
    }

    private method(string) tableau(cotes: Cote[], rangees: string[][], ligne: int) {
        let rangee = (r: int, balise: string) => {
            var html = "";
            for (let i, cote in cotes) {
                let style = match (cote) { Libre => ""; Gauche => " class=\"gauche\""; Centre => " class=\"centre\""; Droite => " class=\"droite\""; };
                let texte = if (i < rangees[r].length) rangees[r][i] else "";
                html += "<${balise}${style}>${phrase.enHtml(texte, if (r == 0) ligne else ligne + r + 1)}</${balise}>";
            }
            return "<tr>${html}</tr>";
        };
        var corps = "";
        for (let r in 1..<rangees.length) { corps += rangee(r, "td") + "\n"; }
        let tete = if (rangees[0].all(t => t == "")) "" else "<thead>${rangee(0, "th")}</thead>\n";
        return "<div class=\"tableau\"><table>\n${tete}<tbody>\n${corps}</tbody>\n</table></div>";
    }
}

private method(string) sansLiens(texte: string) { return if (texte.contains("](")) sansMarques(texte) else texte; }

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
        "site.txt:5 : « taille » est inconnu ; les réglages sont titre, menu, dehors, langue, couleur", "site.txt:6 : il faut « nom : valeur »", "site.txt : le menu cite « absent.md », qui n'existe pas"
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

test "donne à chaque titre l'ancre de GitHub" {
    let prises: string[] = [];
    for (let t in ["7. Quand il n'y a rien : null", "Membres `private`", "Été", "Été", "Été", "a_b — c"]) { prises.push(ancreDe(t, prises)); }
    check(prises == ["7-quand-il-ny-a-rien--null", "membres-private", "été", "été-1", "été-2", "a_b--c"]);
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
