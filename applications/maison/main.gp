// Ma maison. Dans ce dossier :
//
//     gallop run                          ouvre sa maison
//     gallop run exemple                  une maison meublée, pour essayer : rien n'est gardé
//     gallop run autre.json               ouvre un autre fichier
//     gallop run plan IMAGE.png           écrit le plan, avec ses mesures, dans une image
//     gallop run photo IMAGE.png          photographie la plus grande pièce ; « --piece Cuisine --heure 21h30 » pour choisir
import app;
import catalogue;
import commands;
import dessin;
import documents;
import dossier;
import elements;
import exemple;
import fichier;
import modele;
import plan;
import scene;
import visite;
import volume;

method(int) main(args: string[]) {
    let c = Commands("Ma maison");
    c.command("[FICHIER]", "ouvre ce fichier .json, ou votre maison", a => {
        let fichier = a.find("FICHIER") ?? fichierHabituel();
        if (!fichier.endsWith(".json")) { throw CommandError { message: "« ${fichier} » n'est ni une commande, ni un fichier .json. « --help » montre les commandes." }; }
        return ouvre(fichier);
    });
    c.command("exemple", "une maison meublée, pour essayer : rien n'est gardé", a => ouvre(null));
    c.command("plan IMAGE [--maison FICHIER]", "écrit le plan, avec ses mesures, dans une image .png", a => {
        enregistre(feuille(celle(a.find("--maison")), 1800, 1300), a.text("IMAGE"));
        return 0;
    });
    c.command("photo IMAGE [--maison FICHIER] [--piece NOM] [--heure HEURE] [--rayons N]", "photographie la plus grande pièce, ou celle de ce nom", a => {
        photographie(celle(a.find("--maison")), a.text("IMAGE"), a.find("--piece"), a.find("--heure") ?? "14h", a.number("--rayons") ?? 100);
        return 0;
    });
    return c.run(args);
}

// Celle de ce fichier, celle de l'exemple si l'on demande « exemple », ou la sienne.
private method(Maison) celle(chemin: string?) {
    if ((chemin ?? "") == "exemple") { return maisonDExemple(); }
    let la = chemin ?? fichierHabituel();
    if (!fileExists(la)) { throw CommandError { message: if (chemin == null) "Vous n'avez pas encore dessiné de maison. « --maison exemple » se sert de celle d'exemple." else "${la} n'existe pas" }; }
    try { return fichierDe(la).read()!; } catch (e: DocumentError) { throw CommandError { message: e.message }; }
}

private method enregistre(image: Canvas, chemin: string) {
    if (!chemin.toLower().endsWith(".png")) { throw CommandError { message: "« ${chemin} » doit finir par .png" }; }
    try { image.save(chemin); } catch (e: MediaError) { throw CommandError { message: e.message }; }
}

private method photographie(m: Maison, chemin: string, nom: string?, heure: string, rayons: int) {
    let p = Plan(m);
    if (p.salles.length == 0) { throw CommandError { message: "Cette maison n'a pas encore de pièce." }; }
    let salle = if (nom == null) null else p.salles.find(s => s.piece.nom.toLower() == nom.toLower());
    if (nom != null && salle == null) { throw CommandError { message: "Il n'y a pas de pièce « ${nom} ». Il y a : ${p.salles.map(s => s.piece.nom).join(", ")}." }; }
    let t = now();
    let moment = date(t.year, t.month, t.day).addMinutes(minutesDe(heure) ?? throw CommandError { message: "« ${heure} » n'est pas une heure, comme 16h30." });
    try {
        let photo = Photo(Visite(p, Magasin { }, Images { }, salle), moment, PHOTO_LARGE, PHOTO_HAUTE);
        var dit = 0;
        while (photo.rayons < max(1, rayons)) {
            photo.avance(1);
            if (photo.rayons / 10 > dit) { dit = photo.rayons / 10; eprintln("${photo.rayons} rayons par point sur ${rayons}"); }
        }
        enregistre(photo.image, chemin);
    } catch (e: SceneError) { throw CommandError { message: "Pas de 3D ici : ${e.message}" }; }
}

// 16h30, 16:30 ou 16h, en minutes.
method(int?) minutesDe(heure: string) {
    let m = heure.toLower().replace(":", "h").split('h');
    let h = m[0].trim().toInt() ?? return null;
    let reste = if (m.length < 2 || m[1].trim() == "") 0 else m[1].trim().toInt() ?? return null;
    return if (m.length <= 2 && tient(h, 23) && tient(reste, 59)) h * 60 + reste else null;
}
private method(bool) tient(n: int, plus: int) { return n >= 0 && n <= plus; }

// null : la maison d'exemple.
private method(int) ouvre(chemin: string?) {
    try { lance(fichierDe(chemin)); }
    catch (e: MediaError) { eprintln("Pas de fenêtre : ${e.message}"); return 1; }
    return 0;
}

private method lance(fichier: Document<Maison>) {
    let page = Page(Window("Ma maison", 1200, 760));
    var maison = Maison { };
    try { maison = if (fichier.path == null) maisonDExemple() else fichier.read() ?? Maison { }; }
    catch (e: DocumentError) {
        let ancienne = fichier.previous();
        if (!demandeLaCopie(page, e.message, ancienne != null) || ancienne == null || !fichier.save(ancienne)) { return; }
        maison = ancienne;
    }
    let app = App(page, Dossier(fichier, maison), () => now());
    while (page.window.isOpen()) {
        app.dessine();
        page.window.show();
        page.window.waitForInput(app.repos());
    }
    app.dossier.garde();
}

// Sur un fichier que l'on ne peut pas lire : dire pourquoi, et laisser choisir. Vrai pour reprendre la version précédente.
private method(bool) demandeLaCopie(page: Page, message: string, aUneCopie: bool) {
    let w = page.window;
    while (w.isOpen()) {
        page.begin();
        let z = area(200, 250, w.width - 400, 220);
        page.card(z);
        w.text(z.x + 28, z.y + 24, "La maison ne se lit pas", 22, ink());
        w.text(z.x + 28, z.y + 68, w.fitText(message, 15, z.width - 56), 15, danger());
        w.text(z.x + 28, z.y + 98, "Rien n'a été modifié.${if (aUneCopie) " La version d'avant la dernière séance est encore là." else ""}", 15, paleInk());
        if (page.button(area(z.x + 28, z.bottom() - 62, 120, 38), "Quitter", Style.Plain)) { w.close(); }
        if (aUneCopie && page.button(area(z.x + 160, z.bottom() - 62, 250, 38), "Ouvrir la version d'avant", Style.Strong)) { return true; }
        w.show();
        w.waitForInput(1);
    }
    return false;
}
