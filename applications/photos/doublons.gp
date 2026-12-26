// Les photos qui sont en double : exactement les mêmes octets, quels que soient leur nom et leur dossier.
import photo;

private let MORCEAU = 65536;

// Une photo et ses copies.
class Groupe {
    let photos: Photo[];
    var gardee: int;                // le rang de celle que l'on garde
    var estIgnore: bool = false;    // on les garde toutes

    constructor(photos: Photo[]) { this.photos = photos; gardee = meilleure(photos); }

    // Celles dont on peut se passer.
    method(Photo[]) enTrop() {
        let autres: Photo[] = [];
        if (!estIgnore) { for (let i, p in photos) { if (i != gardee) { autres.push(p); } } }
        return autres;
    }
}

// Cherche celles qui ont la même taille, puis compare vraiment. D'abord les groupes qui prennent le plus de place pour rien.
method(Groupe[]) doublons(photos: Photo[]) {
    let parTaille: Photo[][int] = [];
    for (let p in photos) {
        parTaille[p.taille] ??= [];
        parTaille[p.taille]?.push(p);
    }
    let suspectes = parTaille.values().filter(g => g.length > 1).flatten();
    let empreintes = suspectes.parallelMap(p => empreinte(p.chemin));
    let memes: Photo[][string] = [];
    for (let i, p in suspectes) {
        if (let e = empreintes[i]) {
            let cle = "${p.taille} ${e}";
            memes[cle] ??= [];
            memes[cle]?.push(p);
        }
    }
    let groupes = memes.values().filter(g => g.length > 1).map(g => Groupe(g));
    groupes.sortBy(g => -g.photos[0].taille * (g.photos.length - 1));
    return groupes;
}

// Un nombre qui résume tout le fichier ; null s'il est illisible.
private method(int?) empreinte(chemin: string) {
    var h = 0;
    let taille = fileSize(chemin);
    if (taille == null) { return null; }
    for (let place in 0..<taille by MORCEAU) {
        let octets = readBytes(chemin, place, MORCEAU);
        if (octets == null) { return null; }
        for (let o in octets) { h = (h ^ o) * 0x100000001B3; }
        h ^= h >>> 29;
    }
    return h;
}

// Ces deux fichiers ont-ils exactement le même contenu ? Relu octet par octet : c'est ce qui permet d'en retirer un.
method(bool) identiques(a: string, b: string) {
    let taille = fileSize(a);
    if (taille == null || taille != fileSize(b)) { return false; }
    for (let place in 0..<taille by MORCEAU) {
        let ici = readBytes(a, place, MORCEAU);
        let la = readBytes(b, place, MORCEAU);
        if (ici == null || la == null || ici != la || ici.length == 0) { return false; }
    }
    return true;
}

// Le rang de celle qu'il vaut mieux garder : celle qui a une date, car seul son nom peut la dire ; puis pas une « copie », puis dans le dossier
// le moins profond, puis au nom le plus court.
private method(int) meilleure(photos: Photo[]) {
    let rangs = photos.map(p => photos.indexOf(p) ?? 0);
    rangs.sortBy(i => photos[i].chemin);
    rangs.sortBy(i => (if (estUneCopie(photos[i].nom())) 1000000 else 0) + photos[i].chemin.split('/').length * 1000 + photos[i].nom().length);
    rangs.sortBy(i => if (photos[i].date == null) 1 else 0);
    return rangs[0];
}

private method(bool) estUneCopie(nom: string) {
    let petit = nom.toLower();
    return petit.contains("copie") || petit.contains("copy") || petit.contains(" (") && petit.contains(").");
}

test "trouve les mêmes photos, et seulement elles" {
    let d = createTempFolder()!;
    createFolder("${d}/vrac/tri");
    let gros = (n: int) => { let o = [7; 70000]; o[69999] = n; return o; };       // le dernier octet, dans le second morceau
    for (let nom, o in ["vrac/tri/a.jpg": gros(1), "vrac/b.jpg": gros(1), "a (1).jpg": gros(1), "c.jpg": gros(2), "d.jpg": [1], "e.jpg": [2], "f.jpg": [1]]) {
        writeBytes("${d}/${nom}", o);
    }
    let photo = (nom: string) => photoDe("${d}/${nom}")!;
    let g = doublons(["vrac/tri/a.jpg", "c.jpg", "vrac/b.jpg", "a (1).jpg", "d.jpg", "e.jpg", "f.jpg"].map(photo));
    check(g.map(x => x.photos.map(p => p.nom()).join(" ")) == ["a.jpg b.jpg a (1).jpg", "d.jpg f.jpg"]);
    check(g[0].gardee == 1 && g[0].enTrop().map(p => p.nom()) == ["a.jpg", "a (1).jpg"]);
    writeBytes("${d}/vrac/tri/IMG_20261225_183005 (1).jpg", [1]);
    let datee = doublons(["d.jpg", "vrac/tri/IMG_20261225_183005 (1).jpg"].map(photo))[0];
    check(datee.gardee == 1);                               // la seule dont le nom dit la date
    g[0].estIgnore = true;
    check(g[0].enTrop().length == 0);
    check(identiques("${d}/a (1).jpg", "${d}/vrac/b.jpg") && !identiques("${d}/c.jpg", "${d}/vrac/b.jpg"));
    check(!identiques("${d}/d.jpg", "${d}/e.jpg") && !identiques("${d}/d.jpg", "${d}/absent.jpg") && !identiques("${d}/absent", "${d}/absent"));
    runProgram("rm", ["-r", d]);
}
