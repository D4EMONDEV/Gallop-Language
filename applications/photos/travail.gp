// Ce qui touche aux fichiers : ranger, défaire un rangement, mettre des copies à la corbeille. Chaque travail se fait dans une tâche, pendant
// que la fenêtre montre où il en est. Rien n'est jamais écrasé ni effacé.
import doublons;
import photo;

enum Sort { Fait, DejaLa, Rate }        // ce qu'il est advenu d'un fichier

// Un fichier qui a changé de place, ou sa copie.
struct Trajet { de: string; vers: string; }

private struct Pas { sort: Sort; trajet: Trajet?; }

class Travail {
    let titre: string;                  // « Rangement »
    let total: int;
    var faits: int = 0;
    var dejaLa: int = 0;
    var rates: int = 0;
    let trajets: Trajet[] = [];         // dans l'ordre où ils ont été faits
    var estFini: bool = false;
    private let nouvelles: Channel<Pas>;
    private let tache: Task;

    // `fais` s'occupe du fichier de ce rang, dans la tâche.
    constructor(titre: string, total: int, fais: (int) => Pas) {
        this.titre = titre;
        this.total = total;
        let canal = Channel<Pas>();
        nouvelles = canal;
        tache = start(() => {
            for (let i in 0..<total) {
                if (isCancelled()) { break; }
                canal.send(fais(i));
            }
            canal.close();
        });
    }

    method(int) regardes() { return faits + dejaLa + rates; }
    method(bool) estArrete() { return estFini && regardes() < total; }

    // Prend connaissance de ce qui est fait, sans attendre. Vrai quand tout vient de se terminer.
    method(bool) avance() {
        if (estFini) { return false; }
        let etaitDone = tache.isDone();         // avant de vider le canal : plus rien n'y arrivera ensuite
        while (let p = nouvelles.receive(0)) {
            match (p.sort) { Fait => { faits++; } DejaLa => { dejaLa++; } Rate => { rates++; } }
            if (let t = p.trajet) { trajets.push(t); }
        }
        estFini = etaitDone;
        return estFini;
    }

    // Le fichier en cours se termine, puis plus rien.
    method arrete() { tache.cancel(); }

    // Attend la fin.
    method(Travail) termine() {
        while (!avance()) { sleep(0.002); }
        return this;
    }
}

// --- Ranger ---

// Le dossier d'une photo : « 2026/2026-12 ». L'année est répétée pour que le nom du mois se suffise.
method(string) placeDe(photo: Photo) {
    if (let d = photo.date) { return "${d.year}/${d.year}-${d.month.alignRight(2, '0')}"; }
    return "Sans date";
}

// Copie ces photos dans un dossier par mois, ou les y déplace.
method(Travail) range(photos: Photo[], destination: string, deplace: bool) {
    return Travail("Rangement", photos.length, i => {
        let p = photos[i];
        let dossier = "${destination}/${placeDe(p)}";
        return if (createFolder(dossier)) pose(p.chemin, dossier, deplace) else Pas { sort: Sort.Rate, trajet: null };
    });
}

// Met ce fichier dans ce dossier. Si un autre y porte déjà son nom, il devient « photo (2).jpg ».
private method(Pas) pose(chemin: string, dossier: string, deplace: bool) {
    let nom = nomDe(chemin);
    let fin = extension(nom);
    let debut = if (fin == "") nom else nom.substring(0, nom.length - fin.length - 1);
    for (let n in 1..1000) {
        let vers = "${dossier}/${debut}${if (n > 1) " (${n})" else ""}${if (fin == "") "" else ".${fin}"}";
        if (vers == chemin || fileExists(vers) && identiques(chemin, vers)) { return Pas { sort: Sort.DejaLa, trajet: null }; }
        if (fileExists(vers) || folderExists(vers)) { continue; }
        let estPose = if (deplace) moveFile(chemin, vers) else copyFile(chemin, vers);
        return if (estPose) Pas { sort: Sort.Fait, trajet: Trajet { de: chemin, vers: vers } } else Pas { sort: Sort.Rate, trajet: null };
    }
    return Pas { sort: Sort.Rate, trajet: null };
}

// Remet chaque fichier déplacé où il était, en commençant par le dernier.
method(Travail) remets(trajets: Trajet[]) {
    return Travail("Retour en arrière", trajets.length, i => {
        let t = trajets[trajets.length - 1 - i];
        if (!moveFile(t.vers, t.de)) { return Pas { sort: Sort.Rate, trajet: null }; }
        let mois = dossierDe(t.vers);           // les dossiers qui ne servent plus : seuls les vides s'effacent
        if (deleteFolder(mois)) { deleteFolder(dossierDe(mois)); }
        return Pas { sort: Sort.Fait, trajet: null };
    });
}

// --- Corbeille ---

method(bool) aUneCorbeille() { return runProgram("sh", ["-c", "command -v gio > /dev/null"]) == 0; }

private struct Copie { photo: Photo; gardee: Photo; }

// Met à la corbeille du bureau les copies de ces groupes, après avoir vérifié que celle que l'on garde est là, et identique.
method(Travail) jette(groupes: Groupe[]) {
    let copies = groupes.map(g => g.enTrop().map(p => Copie { photo: p, gardee: g.photos[g.gardee] })).flatten();
    return Travail("Mise à la corbeille", copies.length, i => {
        let c = copies[i];
        let estSure = c.photo.chemin != c.gardee.chemin && identiques(c.photo.chemin, c.gardee.chemin);
        let code = if (estSure) runProgram("gio", ["trash", "--", c.photo.chemin]) else null;
        let estFait = code == 0 && !fileExists(c.photo.chemin);
        return Pas { sort: if (estFait) Sort.Fait else Sort.Rate, trajet: if (estFait) Trajet { de: c.photo.chemin, vers: "" } else null };
    });
}

private method(string[]) contenu(dossier: string) {
    let tout: string[] = [];
    for (let nom in listFolder(dossier) ?? []) {
        let chemin = "${dossier}/${nom}";
        if (folderExists(chemin)) { tout.pushAll(contenu(chemin).map(c => "${nom}/${c}")); } else { tout.push(nom); }
    }
    return tout;
}

test "range sans jamais écraser, et sait revenir en arrière" {
    let d = createTempFolder()!;
    createFolder("${d}/vrac/bis");
    writeFile("${d}/vrac/20261225.jpg", "a");
    writeFile("${d}/vrac/bis/20261225.jpg", "b");       // le même nom, une autre photo
    writeFile("${d}/vrac/bis/20261225 (3).jpg", "a");
    writeFile("${d}/vrac/chat", "c");
    let photos = ["20261225.jpg", "bis/20261225.jpg", "chat", "absent.jpg"].map(n => Photo { chemin: "${d}/vrac/${n}", taille: 1, date: dateDuNom(nomDe(n)) });
    let avant = contenu("${d}/vrac");

    let copie = range(photos, "${d}/album", false).termine();
    check([copie.faits, copie.dejaLa, copie.rates] == [3, 0, 1]);
    check(contenu("${d}/album") == ["2026/2026-12/20261225 (2).jpg", "2026/2026-12/20261225.jpg", "Sans date/chat"]);
    check(readFile("${d}/album/2026/2026-12/20261225 (2).jpg") == "b");
    let encore = range(photos, "${d}/album", true).termine();
    check([encore.faits, encore.dejaLa, encore.rates] == [0, 3, 1] && contenu("${d}/vrac") == avant);

    let move = range(photos, "${d}/neuf", true).termine();
    check(move.faits == 3 && contenu("${d}/vrac") == ["bis/20261225 (3).jpg"]);
    let retour = remets(move.trajets).termine();
    check(retour.faits == 3 && retour.rates == 0 && contenu("${d}/vrac") == avant);
    check(contenu("${d}/neuf").length == 0 && listFolder("${d}/neuf") == []);
    runProgram("rm", ["-r", d]);
}

test "un rangement arrêté dit ce qu'il a fait, et se défait" {
    let d = createTempFolder()!;
    createFolder("${d}/vrac");
    for (let i in 1..400) { writeFile("${d}/vrac/${i}.jpg", "${i}"); }
    let photos = listFolder("${d}/vrac")!.map(n => photoDe("${d}/vrac/${n}")!);
    let t = range(photos, "${d}/album", true);
    while (t.regardes() < 3) { t.avance(); }
    t.arrete();
    t.termine();
    check(t.regardes() >= 3 && t.rates == 0 && t.trajets.length == t.faits && t.estArrete() == (t.faits < 400));
    check(listFolder("${d}/vrac")!.length == 400 - t.faits && listFolder("${d}/album/Sans date")!.length == t.faits);
    check(remets(t.trajets).termine().faits == t.faits && listFolder("${d}/vrac")!.length == 400);
    runProgram("rm", ["-r", d]);

    let lent = Travail("Lent", 1000, i => {
        let fin = clock() + 0.002;              // et non sleep, qui s'arrêterait de lui-même
        while (clock() < fin) { }
        return Pas { sort: Sort.Fait, trajet: null };
    });
    while (lent.regardes() < 2) { lent.avance(); }
    lent.arrete();
    check(lent.termine().estArrete() && lent.faits < 1000);
}

test "une photo déjà à sa place n'est pas un problème" {
    let d = createTempFolder()!;
    createFolder("${d}/2026/2026-12");
    let chemin = "${d}/2026/2026-12/20261225.jpg";
    writeFile(chemin, "a");
    let t = range([photoDe(chemin)!], d, true).termine();
    check(t.dejaLa == 1 && fileExists(chemin));
    runProgram("rm", ["-r", d]);
}
