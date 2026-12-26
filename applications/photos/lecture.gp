// Lire un dossier entier sans figer la fenêtre : une tâche le parcourt, et raconte au fur et à mesure ce qu'elle trouve.
import photo;

private let PAQUET = 100;               // photos lues entre deux nouvelles

private enum Nouvelle { Trouvees(nombre: int), Lues(photos: Photo[], regardees: int), Illisibles(nombre: int) }

class Lecture {
    let dossier: string;
    var trouvees: int = 0;              // photos rencontrées dans les dossiers
    var regardees: int = 0;             // parmi elles, celles que l'on a essayé de lire
    var illisibles: int = 0;            // dossiers interdits, noms qui ne sont pas du texte, photos vides
    let photos: Photo[] = [];
    var estFinie: bool = false;
    private let nouvelles: Channel<Nouvelle>;
    private let tache: Task;

    constructor(dossier: string) {
        this.dossier = dossier;
        let canal = Channel<Nouvelle>();
        nouvelles = canal;
        tache = start(() => {
            let parcours = Parcours { };
            parcours.explore(dossier, n => { canal.send(Nouvelle.Trouvees(n)); });
            canal.send(Nouvelle.Illisibles(parcours.illisibles));
            let chemins = parcours.photos;
            for (let i in 0..<chemins.length by PAQUET) {
                let morceau = chemins.slice(i, min(i + PAQUET, chemins.length));
                let lues: Photo[] = [];
                for (let p in morceau.parallelMap(photoDe)) { if (p != null) { lues.push(p); } }
                canal.send(Nouvelle.Lues(lues, morceau.length));
            }
            canal.close();
        });
    }

    // Prend connaissance de ce qui est arrivé, sans jamais attendre. Vrai s'il y a de nouvelles photos.
    method(bool) avance() {
        let combien = photos.length;
        let etaitFinie = tache.isDone();        // avant de vider le canal : plus rien n'y arrivera ensuite
        while (let n = nouvelles.receive(0)) {
            match (n) {
                Trouvees(nombre) => { trouvees = nombre; }
                Lues(paquet, nombre) => { photos.pushAll(paquet); regardees += nombre; illisibles += nombre - paquet.length; }
                Illisibles(nombre) => { illisibles += nombre; }
            }
        }
        estFinie = etaitFinie;
        return photos.length > combien;
    }

    method arrete() { tache.cancel(); }
}

// Les photos d'un dossier et de tous ceux qu'il contient.
class Parcours {
    let photos: string[] = [];
    var illisibles: int = 0;
    private let vus: bool[string] = [];             // un lien peut ramener dans un dossier déjà vu

    method explore(depart: string, raconte: (int) => void) {
        let attente = [depart];
        while (attente.length > 0) {
            let dossier = fullPath(attente.pop());
            if (dossier == null || vus.contains(dossier)) { continue; }
            vus[dossier] = true;
            let noms = listFolder(dossier);
            if (noms == null) { illisibles++; continue; }
            let avant = photos.length;
            let base = if (dossier == "/") "" else dossier;
            for (let nom in noms) {
                if (nom.startsWith(".")) { continue; }                  // la corbeille d'une clé, les vignettes d'un autre programme...
                let chemin = "${base}/${nom}";
                if (folderExists(chemin)) { attente.push(chemin); }
                else if (nom.contains('\u{FFFD}') && !fileExists(chemin)) { illisibles++; }        // listFolder n'a pas pu écrire ce nom
                // Un lien vers une photo n'est pas une photo de plus.
                else if (estUnePhoto(nom) && fullPath(chemin) == chemin) { photos.push(chemin); }
            }
            if (photos.length != avant) { raconte(photos.length); }
        }
    }
}

// Lit tout, en attendant la fin.
method(Lecture) lisTout(dossier: string) {
    let l = Lecture(dossier);
    while (!l.estFinie) { l.avance(); sleep(0.002); }
    return l;
}

test "parcourt les sous-dossiers, une seule fois chacun" {
    let d = createTempFolder()!;
    createFolder("${d}/été/plage");
    createFolder("${d}/.cache");
    for (let f in ["20261225.jpg", "notes.txt", "été/b.PNG", "été/plage/c.jpg", ".cache/d.jpg"]) { writeFile("${d}/${f}", "x"); }
    runProgram("ln", ["-s", "..", "${d}/été/boucle"]);
    runProgram("ln", ["-s", "${d}/été/b.PNG", "${d}/lien.png"]);
    let l = lisTout("${d}/été/..");
    let noms = l.photos.map(p => "${p.chemin.substring(d.length)} ${p.date?.year ?? 0}");
    noms.sort();
    check(noms == ["/20261225.jpg 2026", "/été/b.PNG 0", "/été/plage/c.jpg 0"]);
    check(l.trouvees == 3 && l.regardees == 3 && l.illisibles == 0);
    writeFile("${d}/été/plage/vide.jpg", "");                     // ni un fichier vide, ni un tube, dont la lecture ne finirait jamais
    runProgram("mkfifo", ["${d}/été/plage/tube.jpg"]);
    let autre = lisTout("${d}/été/plage");
    check(autre.photos.length == 1 && autre.regardees == 3 && autre.illisibles == 2);
    runProgram("sh", ["-c", "cd \"$1\" && mkdir ferme && chmod 0 ferme && echo x > \"$(printf 'lat\\351.jpg')\"", "sh", "${d}/été/plage"]);
    check(lisTout("${d}/été/plage").illisibles == 4);       // plus un dossier interdit, et un nom qui n'est pas du texte
    check(lisTout("${d}/absent").photos.length == 0);
    runProgram("rm", ["-r", d]);
}

test "une lecture que l'on arrête n'empêche pas la suivante" {
    let d = createTempFolder()!;
    for (let i in 1..250) { writeFile("${d}/${i}.jpg", "x"); }
    let abandonnees = [0; 20].map(n => { let l = Lecture(d); l.arrete(); return l; });
    check(lisTout(d).photos.length == 250);
    let l = Lecture(d);
    while (l.regardees < 100) { sleep(0.001); l.avance(); }         // les photos arrivent au fur et à mesure
    check(l.photos.length == l.regardees && l.trouvees == 250);
    for (let l in abandonnees) {
        while (!l.estFinie) { l.avance(); sleep(0.001); }
        check(l.photos.length <= 250);
    }
    runProgram("rm", ["-r", d]);
}
