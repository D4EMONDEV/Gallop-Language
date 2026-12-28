// Ce que répond le registre à chaque demande. Pour la commande gallop, du JSON, décrit au début de compiler/registry.gp ; pour un navigateur, les pages de pages.gp.
//
// Un nom de paquet ne commence jamais par « - » : ce qui est au registre lui-même est donc sous « /-/ ».
import magasin;
import pages;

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
private struct Erreur { error: string; }
private struct Recue { name: string; version: string; }

// Rien de ce que contient un paquet ne s'exécute dans le navigateur, et aucune page ne va chercher quoi que ce soit ailleurs.
private let PROTECTION = "default-src 'none'; style-src 'self'; img-src 'self'; form-action 'self'; base-uri 'none'; frame-ancestors 'none'";
private let TOUJOURS = "public, max-age=31536000, immutable";       // ce qui ne changera jamais

// La réponse à cette demande. Ne lance rien : une panne imprévue donne une page d'erreur.
method(Response) reponds(m: Magasin, r: Request) {
    let pourGallop = r.path.startsWith("/api/") || r.path.startsWith("/files/");
    let refuse = (statut: int, message: string) => if (pourGallop) enJson(statut, Erreur { error: message })
        else Response { status: statut, body: pageErreur(statut, message) };
    try {
        return protege(if (pourGallop) pourLaCommande(m, r) else pourUnNavigateur(m, r));
    } catch (e: Refus) {
        return protege(refuse(e.statut, e.message));
    } catch (e) {
        eprintln("erreur en répondant à ${r.verb} ${r.path} : ${e}");
        return protege(refuse(500, "le registre a eu un problème ; réessayez plus tard"));
    }
}

private method(Response) protege(r: Response) {
    r.headers["X-Content-Type-Options"] = "nosniff";
    r.headers["Referrer-Policy"] = "no-referrer";
    if (!r.headers.contains("Content-Security-Policy")) { r.headers["Content-Security-Policy"] = PROTECTION; }
    if (!r.headers.contains("Cache-Control")) { r.headers["Cache-Control"] = "no-cache"; }
    return r;
}

private method(Response) enJson<T>(statut: int, valeur: T) {
    return Response { status: statut, body: toJson(valeur), headers: ["Content-Type": "application/json; charset=utf-8"] };
}

private method(Refus) absent(quoi: string) { return Refus { statut: 404, message: quoi }; }

private method seulementLire(r: Request) { if (!(r.verb is "GET" or "HEAD")) { throw Refus { statut: 405, message: "cette adresse ne fait que se lire" }; } }

// --- La commande gallop -------------------------------------------------------------

private method(Response) pourLaCommande(m: Magasin, r: Request) {
    let parties = r.path.split('/').slice(1);
    if (parties == ["api", "packages"] && r.verb == "POST") { return recois(m, r); }
    seulementLire(r);
    if (parties == ["api", "me"]) { return enJson(200, Nom { name: visiteur(m, r).nom }); }
    if (parties == ["api", "packages"]) {
        return enJson(200, Catalogue { packages: cherche(m.catalogue(), r.query["q"] ?? "").map(p => Annonce { name: p.paquet, description: p.description, version: p.version }) });
    }
    if (parties.length == 3 && parties[0] == "api" && parties[1] == "packages") {
        let versions = m.versionsDe(parties[2]);
        if (versions.length == 0) { throw absent("« ${parties[2]} » n'est pas dans le registre"); }
        return enJson(200, Fiche { name: versions[0].paquet, versions: versions.map(v => Edition {
            version: v.version, sha256: v.empreinte, size: v.taille, date: v.date, hidden: v.etat == Etat.Masquee, packages: v.paquets()
        }) });
    }
    if (parties.length == 2 && parties[0] == "files" && parties[1].endsWith(".zip")) {
        // maths-1.0.0.zip ; un nom peut contenir des « - », pas une version
        let titre = parties[1].substring(0, parties[1].length - ".zip".length);
        let tiret = titre.lastIndexOf("-") ?? 0;
        let version = titre.substring(tiret + min(1, tiret));
        let v = m.versionsDe(titre.substring(0, tiret)).find(v => v.version == version);
        if (v == null) { throw absent("« ${titre} » n'est pas dans le registre"); }
        return Response { file: m.archive(v.paquet, v.version), headers: ["Content-Type": "application/zip", "Cache-Control": TOUJOURS] };
    }
    throw absent("cette adresse n'existe pas");
}

// Celui dont la demande porte la clé.
private method(Personne) visiteur(m: Magasin, r: Request) {
    let donnee = r.headers["authorization"] ?? "";
    if (!donnee.startsWith("Bearer ")) { throw Refus { statut: 401, message: "il faut une clé ; donnez la vôtre à « gallop login »" }; }
    return m.aQui(donnee.substring("Bearer ".length).trim()) ?? { throw Refus { statut: 401, message: "cette clé n'est pas, ou n'est plus, dans le registre ; redonnez-la à « gallop login »" }; };
}

private method(Response) recois(m: Magasin, r: Request) {
    let auteur = visiteur(m, r);
    let c = m.publie(auteur, r.bytes());
    eprintln("${now()} ${c.name} ${c.version} publié par ${auteur.nom}");
    return enJson(201, Recue { name: c.name, version: c.version });
}

// --- Un navigateur ------------------------------------------------------------------

private method(Response) pourUnNavigateur(m: Magasin, r: Request) {
    seulementLire(r);
    if (r.path == "/") {
        let mot = (r.query["q"] ?? "").trim();
        return Response { body: pageCatalogue(cherche(m.catalogue(), mot), mot) };
    }
    let parties = r.path.split('/').slice(1);
    match (r.path) {
        "/-/style.css" => return Response { file: inside("allure/style.css") };
        "/-/logo.png", "/favicon.ico" => return Response { file: inside("allure/logo.png"), headers: ["Cache-Control": "public, max-age=86400"] };
        "/-/aide" => return Response { body: pageAide() };
        else => { }
    }
    let versions = m.versionsDe(parties[0]);
    if (versions.length == 0) { throw absent("Aucun paquet ne s'appelle « ${parties[0]} »."); }
    // maths, /maths/1.0.0, /maths/1.0.0/fichiers, /maths/1.0.0/fichiers/essais/un.gp, ou « brut » pour ce seul fichier
    if (parties.length == 1) { return laFiche(m, versions.find(v => v.etat == Etat.Visible) ?? versions[0], versions); }
    let v = versions.find(v => v.version == parties[1]) ?? { throw absent("« ${versions[0].paquet} » n'a pas de version « ${parties[1]} »."); };
    if (parties.length == 2) { return laFiche(m, v, versions); }
    let dossier = m.fichiersDe(v);
    let fichiers = listAllFiles(dossier)!.map(f => f.substring(dossier.length + 1));
    if (parties.length == 3 && parties[2] == "fichiers") { return Response { body: pageFichiers(v, fichiers, dossier) }; }
    let chemin = parties.slice(3).join("/");
    // Un fichier n'est lu que s'il est dans la liste : aucune adresse ne fait sortir de ce dossier.
    if (!fichiers.contains(chemin) || !(parties[2] is "fichiers" or "brut")) { throw absent("Ce fichier n'est pas dans ${v.paquet} ${v.version}."); }
    if (parties[2] == "fichiers") { return Response { body: pageFichier(v, chemin, "${dossier}/${chemin}") }; }
    return Response { file: "${dossier}/${chemin}", headers: ["Content-Type": sorteBrute(chemin), "Cache-Control": TOUJOURS,
        "Content-Security-Policy": "default-src 'none'; style-src 'unsafe-inline'; sandbox"] };
}

private method(Response) laFiche(m: Magasin, v: Publiee, versions: Publiee[]) {
    let dossier = m.fichiersDe(v);
    let nom = ["README.md", "readme.md", "Readme.md"].find(n => fileExists("${dossier}/${n}"));
    return Response { body: pagePaquet(v, versions, if (nom != null) readFile("${dossier}/${nom}") ?? "" else "") };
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
