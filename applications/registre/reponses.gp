// Ce que répond le registre à chaque adresse. Pour la commande gallop, du JSON, décrit au début de compiler/registry.gp ; pour un navigateur, les pages de pages.gp.
//
// Un nom de paquet ne commence jamais par « - » : ce qui est au registre lui-même est donc sous « /-/ ».
import magasin;
import pages;
import website;

private struct Annonce { name: string; description: string; version: string; }
private struct Catalogue { packages: Annonce[]; }
private struct Edition {
    version: string;
    sha256: string;
    size: int;
    date: DateTime;
    hidden: bool;
    packages: string[string];
}
private struct Fiche { name: string; versions: Edition[]; }
private struct Nom { name: string; }
private struct Recue { name: string; version: string; }

// Rien de ce que contient un paquet ne s'exécute dans le navigateur, et aucune page ne va chercher quoi que ce soit ailleurs.
private let PROTECTION = "default-src 'none'; style-src 'self'; img-src 'self'; form-action 'self'; base-uri 'none'; frame-ancestors 'none'";
private let TOUJOURS = "public, max-age=31536000, immutable";       // ce qui ne changera jamais

method(Site) leSite(m: Magasin) {
    let site = Site("Paquets Gallop");
    site.layout = (titre, contenu) => page(titre, contenu, "");
    site.headers["Content-Security-Policy"] = PROTECTION;
    site.headers["Referrer-Policy"] = "no-referrer";
    pourLaCommande(site, m);
    pourUnNavigateur(site, m);
    return site;
}

private method(WebError) absent(quoi: string) { return WebError { status: 404, message: quoi }; }

// --- La commande gallop -------------------------------------------------------------

private method pourLaCommande(site: Site, m: Magasin) {
    site.get("/api/me", v => v.json(Nom { name: visiteur(m, v.request).nom }));
    site.get("/api/packages", v => v.json(Catalogue {
        packages: cherche(m.catalogue(), v.find("q") ?? "").map(p => Annonce { name: p.paquet, description: p.description, version: p.version })
    }));
    site.post("/api/packages", v => {
        let auteur = visiteur(m, v.request);
        let c = m.publie(auteur, v.request.bytes());
        eprintln("${now()} ${c.name} ${c.version} publié par ${auteur.nom}");
        return v.json(Recue { name: c.name, version: c.version }) with { status: 201 };
    });
    site.get("/api/packages/NOM", v => {
        let versions = m.versionsDe(v.text("NOM"));
        if (versions.length == 0) { throw absent("« ${v.text("NOM")} » n'est pas dans le registre"); }
        return v.json(Fiche { name: versions[0].paquet, versions: versions.map(p => Edition {
            version: p.version, sha256: p.empreinte, size: p.taille, date: p.date, hidden: p.etat == Etat.Masquee, packages: p.paquets()
        }) });
    });
    // maths-1.0.0.zip ; un nom peut contenir des « - », pas une version
    site.get("/files/ARCHIVE", v => {
        let titre = v.text("ARCHIVE");
        let tiret = titre.lastIndexOf("-") ?? 0;
        let p = m.versionsDe(titre.substring(0, tiret)).find(p => titre.substring(tiret) == "-${p.version}.zip") ?? throw absent("« ${titre} » n'est pas dans le registre");
        return Response { file: m.archive(p.paquet, p.version), headers: ["Content-Type": "application/zip", "Cache-Control": TOUJOURS] };
    });
}

// Celui dont la demande porte la clé.
private method(Personne) visiteur(m: Magasin, r: Request) {
    let donnee = r.headers["authorization"] ?? "";
    if (!donnee.startsWith("Bearer ")) { throw WebError { status: 401, message: "il faut une clé ; donnez la vôtre à « gallop login »" }; }
    return m.aQui(donnee.substring("Bearer ".length).trim())
        ?? throw WebError { status: 401, message: "cette clé n'est pas, ou n'est plus, dans le registre ; redonnez-la à « gallop login »" };
}

// --- Un navigateur ------------------------------------------------------------------

private method pourUnNavigateur(site: Site, m: Magasin) {
    site.get("/", v => {
        let mot = (v.find("q") ?? "").trim();
        return v.html(pageCatalogue(cherche(m.catalogue(), mot), mot));
    });
    site.get("/-/style.css", v => v.file(inside("allure/style.css")));
    site.get("/-/aide", v => v.html(pageAide()));
    for (let adresse in ["/-/logo.png", "/favicon.ico"]) {
        site.get(adresse, v => Response { file: inside("allure/logo.png"), headers: ["Cache-Control": "public, max-age=86400"] });
    }
    site.get("/NOM", v => {
        let versions = lesVersions(m, v);
        return v.html(laFiche(m, versions.find(p => p.etat == Etat.Visible) ?? versions[0], versions));
    });
    site.get("/NOM/VERSION", v => v.html(laFiche(m, laVersion(m, v), lesVersions(m, v))));
    site.get("/NOM/VERSION/fichiers", v => {
        let p = laVersion(m, v);
        return v.html(pageFichiers(p, fichiersDe(m, p), m.fichiersDe(p)));
    });
    site.get("/NOM/VERSION/fichiers/CHEMIN...", v => {
        let p = laVersion(m, v);
        return v.html(pageFichier(p, v.text("CHEMIN"), leFichier(m, p, v.text("CHEMIN"))));
    });
    // Ce seul fichier, tel quel.
    site.get("/NOM/VERSION/brut/CHEMIN...", v => {
        let chemin = v.text("CHEMIN");
        return Response { file: leFichier(m, laVersion(m, v), chemin), headers: ["Content-Type": sorteBrute(chemin), "Cache-Control": TOUJOURS,
            "Content-Security-Policy": "default-src 'none'; style-src 'unsafe-inline'; sandbox"] };
    });
}

private method(Publiee[]) lesVersions(m: Magasin, v: Visit) {
    let versions = m.versionsDe(v.text("NOM"));
    if (versions.length == 0) { throw absent("Aucun paquet ne s'appelle « ${v.text("NOM")} »."); }
    return versions;
}

private method(Publiee) laVersion(m: Magasin, v: Visit) {
    let versions = lesVersions(m, v);
    return versions.find(p => p.version == v.text("VERSION")) ?? throw absent("« ${versions[0].paquet} » n'a pas de version « ${v.text("VERSION")} ».");
}

private method(string[]) fichiersDe(m: Magasin, p: Publiee) {
    let dossier = m.fichiersDe(p);
    return listAllFiles(dossier)!.map(f => f.substring(dossier.length + 1));
}

// Un fichier n'est lu que s'il est dans la liste : aucune adresse ne fait sortir de ce dossier.
private method(string) leFichier(m: Magasin, p: Publiee, chemin: string) {
    if (!fichiersDe(m, p).contains(chemin)) { throw absent("Ce fichier n'est pas dans ${p.paquet} ${p.version}."); }
    return "${m.fichiersDe(p)}/${chemin}";
}

private method(string) laFiche(m: Magasin, v: Publiee, versions: Publiee[]) {
    let dossier = m.fichiersDe(v);
    let nom = ["README.md", "readme.md", "Readme.md"].find(n => fileExists("${dossier}/${n}"));
    return pagePaquet(v, versions, if (nom != null) readFile("${dossier}/${nom}") ?? "" else "");
}

private method(Publiee[]) cherche(paquets: Publiee[], mot: string) {
    let bas = mot.trim().toLower();
    return paquets.filter(p => p.paquet.toLower().contains(bas) || p.description.toLower().contains(bas));
}

// Une image se montre ; tout le reste n'est que du texte, même une page web : elle ne pourra pas se faire passer pour le registre.
private method(string) sorteBrute(chemin: string) {
    let bas = chemin.toLower();
    for (let fin, sorte in ["png": "image/png", "jpg": "image/jpeg", "jpeg": "image/jpeg", "gif": "image/gif", "webp": "image/webp", "svg": "image/svg+xml"]) {
        if (bas.endsWith(".${fin}")) { return sorte; }
    }
    return "text/plain; charset=utf-8";
}
