// Un premier site, pour commencer autrement que devant une page blanche.
import french;
import pages;

private let REGLAGES_DE_DEPART = """
    # Les réglages du site. Une ligne qui commence par # ne compte pas.
    titre : Mon site
    menu : index.md Accueil, journal/index.md Journal, ecrire.md Écrire une page
    couleur : #2e62d6

    """;

private let ACCUEIL = """
    # Bienvenue

    Ce site est fait de textes simples, un par page. Ouvrez `index.md` dans un éditeur, changez une phrase, enregistrez : cette page change aussitôt.

    ![Un lever de soleil sur des collines](images/collines.svg)

    - Pour voir ce que l'on peut écrire : [Écrire une page](ecrire.md)
    - Pour ajouter une page : créer un fichier `.md` dans ce dossier
    - Pour changer le titre ou la couleur : le fichier `site.txt`

    ## Les dernières nouvelles

    Elles sont dans le [journal](journal/index.md).

    """;

private let JOURNAL = """
    # Journal

    [[pages]]

    """;

private let ECRIRE = """
    # Écrire une page

    Un paragraphe est une suite de lignes. Une ligne vide en commence un autre.

    ## Dans une phrase

    | On écrit | On voit |
    |---|---|
    | `**important**` | **important** |
    | `*un titre de livre*` | *un titre de livre* |
    | `~~une erreur~~` | ~~une erreur~~ |
    | `[l'accueil](index.md)` | [l'accueil](index.md) |
    | `![une image](images/collines.svg)` | l'image elle-même |

    ## Des listes

    ```
    - du pain
    - du lait
      1. entier
      2. ou demi-écrémé
    ```

    - du pain
    - du lait
      1. entier
      2. ou demi-écrémé

    ## Du code

    ```gallop
    method main() {
        println("Bonjour !");           // les couleurs viennent toutes seules
    }
    ```

    ## Une citation

    > Un lien vers une page qui n'existe pas est signalé en bas de l'aperçu, avec le fichier et la ligne.

    """;

private let COLLINES = """
    <svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 800 300" role="img">
    <defs><linearGradient id="ciel" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#9cc3ec"/><stop offset="1" stop-color="#fbe3c0"/></linearGradient></defs>
    <rect width="800" height="300" fill="url(#ciel)"/>
    <circle cx="560" cy="150" r="46" fill="#fff3d0"/>
    <path d="M0 210 C100 130 210 140 300 185 S480 225 600 180 S740 150 800 185 V300 H0Z" fill="#7fa58b"/>
    <path d="M0 250 C120 190 280 190 420 235 S660 265 800 225 V300 H0Z" fill="#4d7a66"/>
    </svg>

    """;

// Faux si le dossier contient déjà quelque chose.
method(bool) creePremierSite(dossier: string, jour: DateTime) {
    if (fileExists(dossier) || (listFolder(dossier) ?? []).length > 0) { return false; }
    let date = "${jour.year}-${jour.month.alignRight(2, '0')}-${jour.day.alignRight(2, '0')}";
    let nouvelle = """
        ---
        titre : Le premier jour
        date : ${date}
        résumé : Ce site est né un ${jour.dayName()}.
        ---

        # Le premier jour

        Une page qui a une date apparaît dans le journal, les plus récentes d'abord.

        """;
    let fichiers = ["site.txt": REGLAGES_DE_DEPART, "index.md": ACCUEIL, "ecrire.md": ECRIRE, "images/collines.svg": COLLINES, "journal/index.md": JOURNAL, "journal/${date}.md": nouvelle];
    for (let dessous in ["images", "journal"]) { if (!createFolder("${dossier}/${dessous}")) { return false; } }
    for (let chemin, texte in fichiers) { if (!writeFile("${dossier}/${chemin}", texte)) { return false; } }
    return true;
}

test "le premier site n'a rien à corriger" {
    let d = createTempFolder()!;
    check(creePremierSite("${d}/a", date(2026, 12, 26)) && !creePremierSite("${d}/a", now()) && creePremierSite(d + "/b", date(2026, 1, 1)));
    let site = lisSite("${d}/a");
    for (let p in site.pages.values()) { site.montre(p); }
    check(site.problemes.map(p => "${p}") == [] && site.pages.length == 4 && site.pages["journal/2026-12-26.md"]!.resume == "Ce site est né un samedi.");
}
