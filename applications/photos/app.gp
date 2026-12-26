// L'application : le dossier ouvert, ce que l'on en sait, et ce qui est en train de se faire.
import boites;
import doublons;
import ecrans;
import elements;
import french;
import images;
import lecture;
import paths;
import photo;
import reglages;
import travail;

class App {
    let page: Page;
    let fichier: string?;                       // où garder les réglages ; null : nulle part
    var reglages: Reglages;
    var dossier: string? = null;
    var lecture: Lecture? = null;
    var rubriques: Rubrique[] = [];
    var groupes: Groupe[] = [];
    var travail: Travail? = null;
    var boite: Boite? = null;
    var ecran: int = 0;                         // 0 : les photos, 1 : les doublons
    let photos: EcranPhotos = EcranPhotos { };
    let copies: EcranDoublons = EcranDoublons { };
    let vignettes: Images = Images(240, 180, 500, 4);
    let grandes: Images = Images(1600, 1000, 6, 2);
    private var recherche: Task<Groupe[]>? = null;
    private var trajets: Trajet[] = [];         // le dernier déplacement, que l'on peut défaire
    private var message: string = "";
    private var finMessage: double = 0;
    private var classement: double = 0;         // la dernière fois que l'on a classé les photos lues

    method dis(texte: string, secondes: double) { message = texte; finMessage = clock() + secondes; }

    // --- Le dossier ---

    method ouvre(chemin: string) {
        photos.oublie();
        rubriques = [];
        ecran = 0;
        reglages.dossier = chemin;
        garde();
        lis(chemin);
    }

    method garde() { if (let f = fichier) { gardeReglages(f, reglages); } }

    private method lis(chemin: string) {
        lecture?.arrete();
        dossier = chemin;
        recherche = null;                       // si elle n'est pas finie, sa réponse ne servira plus
        groupes = [];
        vignettes.oublieTout();
        grandes.oublieTout();
        lecture = Lecture(chemin);
        classement = clock();
    }

    // Prend connaissance de ce que les tâches ont fait depuis l'image d'avant.
    method avance() {
        vignettes.avance();
        grandes.avance();
        if (let l = lecture && !l.estFinie) {
            let estNeuve = l.avance();
            if (l.estFinie || estNeuve && clock() - classement > 0.3) { classement = clock(); classe(); }
            if (l.estFinie) {
                let toutes = l.photos;
                recherche = start(() => doublons(toutes));
                if (l.illisibles > 0) { dis(avisIllisibles(l.illisibles), 8); }
            }
        }
        if (let r = recherche && r.isDone()) { groupes = r.wait(); recherche = null; }
        if (let t = travail && t.avance()) { finit(t); }
    }

    private method classe() { if (let l = lecture) { rubriques = parMois(l.photos); } }

    // Une tâche fait-elle quelque chose qui changera l'écran ?
    method(bool) travaille() { return estOccupee() || vignettes.travaille() || grandes.travaille(); }
    method(bool) estOccupee() { return travail != null || recherche != null || estEnLecture(); }
    method(bool) estEnLecture() { return if (let l = lecture) !l.estFinie else false; }
    method(bool) chercheEncore() { return recherche != null || estEnLecture(); }

    // --- Ce que l'on fait des photos ---

    method commenceRangement(destination: string, deplace: bool) {
        if (!createFolder(destination)) { dis("Impossible de créer le dossier ${shortPath(destination)}", 10); return; }
        if (let l = lecture) {
            reglages.destination = destination;
            garde();
            travail = range(l.photos, destination, deplace);
            trajets = [];
        }
    }

    method commenceCorbeille() {
        if (aUneCorbeille()) { travail = jette(groupes); }
        else { dis("Pas de corbeille ici : il manque le programme « gio » (sudo apt install libglib2.0-bin)", 12); }
    }

    private method finit(t: Travail) {
        travail = null;
        let texte = bilan(t);
        if (t.titre == "Rangement" && t.trajets.length > 0 && !fileExists(t.trajets[0].de)) {
            trajets = t.trajets;                // déplacées, et non copiées
            dis("${texte} · Ctrl+Z pour les remettre où elles étaient", 12);
        } else { dis(texte, 8); }
        if (t.faits > 0 && let d = dossier) { lis(d); }
    }

    private method defais() {
        if (trajets.length == 0) { dis("Rien à défaire", 2); return; }
        travail = remets(trajets);
        trajets = [];
    }

    // --- À l'écran ---

    method dessine() {
        avance();
        let ouverte = boite;
        page.begin();
        page.isActive = ouverte == null;
        if (ouverte == null) { raccourcis(); }
        if (ecran == 0 && photos.estGrande()) { photos.dessineGrande(this); }
        else {
            if (dossier == null) { accueil(); } else if (ecran == 0) { photos.dessine(this); } else { copies.dessine(this); }
            barreDuHaut();
            barreDuBas();
        }
        if (ouverte != null) {
            page.isActive = true;
            if (!ouverte.dessine(this)) { boite = null; }
        }
        if (message != "" && clock() < finMessage && travail == null && !(ecran == 0 && photos.estGrande())) { page.note(message); }
    }

    private method raccourcis() {
        let w = page.window;
        if (w.isDown(Key.Control)) {
            if (w.wasPressed(Key.O)) { choisis(); }
            if (w.wasPressed(Key.Z) && travail == null) { defais(); }
        }
        if (w.wasPressed(Key.F5) && !estOccupee() && let d = dossier) { lis(d); }
    }

    private method choisis() {
        if (travail != null) { return; }
        try { if (let chemin = page.window.chooseFolder()) { ouvre(chemin); } } catch (e: MediaError) { dis(e.message, 10); }
    }

    private method accueil() {
        let w = page.window;
        w.textCenter(area(0, 220, w.width, 40), "Mes photos", 30, ink());
        w.textCenter(area(0, 270, w.width, 30), "Choisissez le dossier où elles sont. Rien n'y sera changé sans que vous le demandiez.", 16, paleInk());
        if (page.button(area((w.width - 220) / 2, 330, 220, 42), "Ouvrir un dossier", Style.Strong)) { choisis(); }
    }

    private method barreDuHaut() {
        let w = page.window;
        w.rect(0, 0, w.width, HAUT, Color.White);
        w.line(0, HAUT, w.width, HAUT, 1, outline());
        if (dossier == null) { return; }
        let trop = groupes.map(g => g.photos.length - 1).sum();
        ecran = page.tabs(20, 14, 36, ["Photos", if (trop > 0) "Doublons (${number(trop)})" else "Doublons"], ecran);
        let total = count(rubriques.filter(r => !r.estMois).map(r => r.photos.length).sum(), "photo");
        let texte = "${total}   ·   ${shortPath(dossier!)}";
        w.textIn(area(260, 14, w.width - 260 - 270, 36), 260, texte, 15, paleInk());
        if (page.button(area(w.width - 236, 14, 98, 36), "Ouvrir", Style.Plain)) { choisis(); }
        let peutRanger = travail == null && !estEnLecture() && rubriques.length > 0;
        if (page.button(area(w.width - 126, 14, 106, 36), "Ranger", if (peutRanger) Style.Strong else Style.Plain) && peutRanger) { boite = BoiteRanger(this); }
    }

    // Où en est ce qui se fait en ce moment.
    private method barreDuBas() {
        let w = page.window;
        var part = 0.0;
        var texte = "";
        if (let t = travail) {
            part = t.regardes() / max(1.0, t.total);
            texte = "${t.titre} : ${number(t.regardes())} sur ${number(t.total)}";
        } else if (let l = lecture && !l.estFinie) {
            part = l.regardees / max(1.0, l.trouvees);
            texte = "Lecture des photos : ${number(l.regardees)} sur ${number(l.trouvees)}";
        } else { return; }
        let z = area(0, w.height - 44, w.width, 44);
        w.rect(z.x, z.y, z.width, z.height, Color.White);
        w.line(0, z.y, w.width, z.y, 1, outline());
        w.textIn(z, 24, texte, 15, ink());
        page.gauge(area(400, z.y + 17, w.width - 400 - 150, 10), part);
        if (let t = travail && page.button(area(w.width - 122, z.y + 6, 102, 32), "Arrêter", Style.Plain)) { t.arrete(); }
    }

    // Avant de quitter : les tâches qui restent finissent ce qu'elles ont commencé.
    method ferme() {
        lecture?.arrete();
        travail?.arrete();
        vignettes.ferme();
        grandes.ferme();
    }
}

method(string) avisIllisibles(n: int) { return if (n > 1) "${number(n)} photos ou dossiers n'ont pas pu être lus" else "Une photo ou un dossier n'a pas pu être lu"; }

// Ce qu'un travail a donné, en une ligne.
method(string) bilan(t: Travail) {
    if (t.dejaLa > 0 && t.dejaLa == t.total) { return "${count(t.total, "photo")} ${if (t.total > 1) "étaient déjà à leur place" else "était déjà à sa place"}"; }
    let morceaux: string[] = [];
    let accord = (n: int, mot: string) => "${count(n, "photo")} ${mot}${if (n > 1) "s" else ""}";
    let verbe = match (t.titre) { "Rangement" => "rangée"; "Mise à la corbeille" => "mise"; else => "remise"; };
    let suite = match (t.titre) { "Rangement" => ""; "Mise à la corbeille" => " à la corbeille"; else => " à sa place"; };
    if (t.faits > 0 || t.dejaLa + t.rates == 0) { morceaux.push(accord(t.faits, verbe) + (if (t.faits > 1 && suite == " à sa place") " à leur place" else suite)); }
    if (t.dejaLa > 0) { morceaux.push("${number(t.dejaLa)} déjà là"); }
    if (t.rates > 0) { morceaux.push("${number(t.rates)} en échec, ${if (t.rates > 1) "toujours à leur place" else "toujours à sa place"}"); }
    if (t.estArrete()) { morceaux.push("arrêté avant la fin"); }
    return morceaux.join(", ");
}
