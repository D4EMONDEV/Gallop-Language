// Montre le site pendant que l'on écrit. La page demande souvent si quelque chose a changé, et se recharge d'elle-même.
import blocs;
import couleurs;
import modele;
import pages;

private let NOUVELLES = "/.nouvelles";

class Apercu {
    let dossier: string;
    let depart: double = clock();               // une page restée ouverte d'une autre fois se recharge aussi
    private var textes: string[string] = [];
    private var version: int = 0;

    // Relit tous les textes : c'est rapide, et rien n'échappe, même deux changements dans la même seconde.
    private method(string) nouvelles() {
        let lus: string[string] = [];
        for (let chemin in listAllFiles(dossier) ?? []) {
            if (chemin.contains("/.") || chemin.startsWith("${dossier}/${SORTIE}/")) { continue; }
            let estTexte = [".md", ".txt", ".html", ".css", ".js", ".svg"].any(fin => chemin.endsWith(fin));
            lus[chemin] = if (estTexte) readFile(chemin) ?? "" else "${fileSize(chemin) ?? 0}";
        }
        if (lus != textes) { version++; textes = lus; }
        return "${depart} ${version}";
    }

    method(Response) reponds(r: Request) {
        if (r.path == NOUVELLES) { return Response { body: nouvelles() }; }
        var site: Site? = null;
        try { site = lisSite(dossier); } catch (e: SiteAbsent) { return Response { body: message("Rien à montrer", e.message) }; }
        if (let page = site!.pageDe(r.path)) { return Response { body: vivante(site!.montre(page), site!.problemes) }; }
        if (site!.pageDe("${r.path}/") != null) { return Response { status: 303, headers: ["Location": enAdresse("${r.path}/")] }; }     // les liens de la page partent de là
        let chemin = r.path.substring(1);
        if (site!.fichiers.contains(chemin)) { return Response { file: "${dossier}/${chemin}" }; }
        if (chemin == STYLE) { return Response { body: FEUILLE, headers: ["Content-Type": "text/css; charset=utf-8"] }; }
        return Response { status: 404, body: message("Cette page n'existe pas", "Aucun texte ne donne ${r.path}. Elle s'affichera ici dès que vous l'aurez écrite.") };
    }

    private method(string) message(titre: string, texte: string) {
        return vivante("<!doctype html><html lang=\"fr\" style=\"--couleur: #2e62d6\"><meta charset=\"utf-8\"><title>${propre(titre)}</title><link rel=\"stylesheet\" href=\"/style.css\">"
            + "<body><div class=\"page\"><main><h1>${propre(titre)}</h1><p>${propre(texte)}</p><p><a href=\"/\">Retour à l'accueil</a></p></main></div></body></html>", []);
    }

    // Ajoute à une page ce qui la fait se recharger, et la liste de ce qui ne va pas.
    private method(string) vivante(html: string, problemes: Probleme[]) {
        let avis = if (problemes.length == 0) "" else """
            <aside style="position: fixed; inset: auto 1rem 1rem 1rem; z-index: 9; max-height: 40vh; overflow: auto; padding: .9rem 1.2rem; border-radius: 10px; background: #7a1f1f; color: #fff; font: 15px/1.5 system-ui, sans-serif; box-shadow: 0 6px 30px #0005">
            <b>À corriger</b>${problemes.map(p => "<br>${propre("${p}")}").join("")}
            </aside>
            """;
        return html + avis + """
            <script>
            const vue = "${nouvelles()}";
            setInterval(async () => {
                try { if (await (await fetch("${NOUVELLES}")).text() !== vue) location.reload(); } catch {}
            }, 400);
            </script>

            """;
    }
}

// Ouvre l'aperçu dans le navigateur, puis répond jusqu'à Ctrl+C.
method(int) montreLeSite(dossier: string) {
    let apercu = Apercu { dossier: dossier };
    for (let port in 8000..8020) {
        let adresse = "http://localhost:${port}/";
        let ouverture = start(() => {
            for (let essai in 1..50) {
                sleep(0.05);
                if (isCancelled()) { return; }
                try { httpGet("${adresse}.nouvelles"); } catch (e: NetworkError) { continue; }
                println("Votre site est ouvert : ${adresse}\nIl change à chaque enregistrement. Ctrl+C pour finir.");
                let code = runProgram("sh", ["-c", "xdg-open \"$1\" > /dev/null 2>&1", "sh", adresse])
                    ?? runProgram("cmd", ["/c", "start", "", adresse]);        // sous Windows
                if (code != 0) { println("Ouvrez cette adresse dans votre navigateur."); }
                return;
            }
        });
        try { serve("localhost", port, r => apercu.reponds(r)); }
        catch (e: NetworkError) { ouverture.cancel(); if (port == 8020) { eprintln("Impossible d'ouvrir l'aperçu : ${e.message}"); } }
    }
    return 1;
}

test "répond à un navigateur, et sait quand quelque chose a changé" {
    let d = createTempFolder()!;
    createFolder("${d}/j");
    writeFile("${d}/index.md", "# Un\n[a](b.md)");
    writeFile("${d}/j/index.md", "# J");
    writeFile("${d}/photo.png", "abc");
    let a = Apercu { dossier: d };
    let demande = (chemin: string) => a.reponds(Request { path: chemin });
    let avant = demande("/.nouvelles").body;
    check(avant == demande("/.nouvelles").body);
    let page = demande("/").body;
    check(page.contains("<h1 id=\"un\">") && page.contains("index.md:2 : « b.md » n'existe pas") && page.contains("const vue = \"${avant}\";"));
    check(demande("/index.html").status == 200 && demande("/style.css").headers["Content-Type"]! == "text/css; charset=utf-8");
    check(demande("/photo.png").file == "${d}/photo.png" && demande("/j/").body.contains("<h1 id=\"j\">") && demande("/j").headers["Location"] == "/j/");
    check(demande("/b.html").status == 404);
    writeFile("${d}/b.md", "# B");
    check(demande("/.nouvelles").body != avant && demande("/b.html").status == 200 && !demande("/").body.contains("À corriger"));
    let ensuite = demande("/.nouvelles").body;
    writeFile("${d}/site/index.html", "x");
    writeFile("${d}/.index.md.swp", "x");
    check(demande("/.nouvelles").body == ensuite);
    deleteFile("${d}/index.md"); deleteFile("${d}/b.md"); deleteFile("${d}/j/index.md");
    check(demande("/").body.contains("Rien à montrer"));
}
