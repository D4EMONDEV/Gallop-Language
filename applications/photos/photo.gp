// Une photo, la date que l'on en connaît, et le classement par mois.
import exif;
import french;
import paths;

struct Photo {
    chemin: string;
    taille: int;                // en octets
    date: DateTime?;

    method(string) nom() { return fileName(chemin); }
}

let GENRES = ["jpg", "jpeg", "png", "gif", "webp", "heic", "heif", "avif", "bmp", "tif", "tiff", "dng", "cr2", "nef", "arw"];

method(bool) estUnePhoto(nom: string) { return !nom.startsWith(".") && GENRES.contains(extension(nom).toLower()); }

// Lit une photo, sauf ce qu'elle montre : sa taille, et la date qu'elle contient ou que dit son nom. null si elle est illisible.
// Un fichier vide n'est pas une photo ; surtout, un tube ou un appareil a l'air vide, et le lire attendrait pour toujours.
method(Photo?) photoDe(chemin: string) {
    let taille = fileSize(chemin);
    if (taille == null || taille == 0) { return null; }
    let prise = dateDePrise((place, nombre) => readBytes(chemin, place, nombre) ?? []);
    return Photo { chemin: chemin, taille: taille, date: prise ?? dateDuNom(fileName(chemin)) };
}

// --- La date que dit un nom ---

// IMG_20261225_183005.jpg, IMG-20261225-WA0012.jpg, « Capture du 2026-12-25 18-30-05.png ».
method(DateTime?) dateDuNom(nom: string) {
    for (let i in 0..<nom.length) {
        if (!estChiffre(nom, i) || estChiffre(nom, i - 1)) { continue; }        // seulement au début d'un nombre
        var fin = i;
        while (estChiffre(nom, fin)) { fin++; }
        if (fin - i == 4) {
            // 2026-12-25 : les deux séparateurs sont les mêmes, et rien ne suit le jour
            if (i + 10 <= nom.length && "-_. ".contains("${nom[i + 4]}") && nom[i + 7] == nom[i + 4] && !estChiffre(nom, i + 10)) {
                if (let d = dateLue(nom, i, i + 5, i + 8, i + 10)) { return d; }
            }
        } else if (fin - i == 8 || fin - i >= 14) {     // 20261225, ou 20261225183005 ; un autre nombre est un numéro
            if (let d = dateLue(nom, i, i + 4, i + 6, i + 8)) { return d; }
        }
    }
    return null;
}

private method(bool) estChiffre(texte: string, i: int) { return i >= 0 && i < texte.length && texte[i] >= '0' && texte[i] <= '9'; }

private method(DateTime?) dateLue(nom: string, annee: int, mois: int, jour: int, fin: int) {
    let deux = (i: int) => if (estChiffre(nom, i) && estChiffre(nom, i + 1)) nom.substring(i, i + 2) else "??";
    let date = "${nom.substring(annee, annee + 4)}-${deux(mois)}-${deux(jour)}";
    let jourSeul = date.toDate();
    if (jourSeul == null || jourSeul.year < 1990 || jourSeul.year > 2100) { return null; }
    var h = fin;        // l'heure est juste après, ou derrière « _ », « - » ou « at »
    while (h < nom.length && h < fin + 4 && " _-.Tatà".contains("${nom[h]}")) { h++; }
    let serre = estChiffre(nom, h + 2);
    let pas = if (serre) 2 else 3;
    return "${date} ${deux(h)}:${deux(h + pas)}:${deux(h + 2 * pas)}".toDate() ?? jourSeul;
}

// --- Classer ---

// Une ligne de la liste de gauche : un mois, une année entière, ou les photos sans date.
struct Rubrique {
    titre: string;
    estMois: bool;
    photos: Photo[];
}

private struct Mois { annee: int; mois: int; }

// La plus récente année d'abord, suivie de ses mois ; les photos aussi, de la plus récente à la plus ancienne.
method(Rubrique[]) parMois(photos: Photo[]) {
    let groupes: Photo[][Mois] = [];
    let sansDate: Photo[] = [];
    let rangees = photos.copy();
    rangees.sortBy(p => p.chemin);
    rangees.reverse();          // parDate les remettra dans l'ordre
    for (let p in rangees) {
        if (let d = p.date) {
            let m = Mois { annee: d.year, mois: d.month };
            groupes[m] ??= [];
            groupes[m]?.push(p);
        } else { sansDate.push(p); }
    }
    let connus = groupes.keys();
    connus.sortBy(m => -(m.annee * 12 + m.mois));
    let rubriques: Rubrique[] = [];
    for (let i, m in connus) {
        if (i == 0 || connus[i - 1].annee != m.annee) {
            let annee = connus.filter(autre => autre.annee == m.annee);
            rubriques.push(Rubrique { titre: "${m.annee}", estMois: false, photos: annee.map(a => parDate(groupes[a]!)).flatten() });
        }
        rubriques.push(Rubrique { titre: capitalized(monthName(m.mois)), estMois: true, photos: parDate(groupes[m]!) });
    }
    sansDate.reverse();
    if (sansDate.length > 0) { rubriques.push(Rubrique { titre: "Sans date", estMois: false, photos: sansDate }); }
    return rubriques;
}

private method(Photo[]) parDate(photos: Photo[]) {
    let t = photos.copy();
    t.sortBy(p => p.date!);
    t.reverse();
    return t;
}

// --- Écrire en français ---

// « 25 décembre 2026 à 18 h 30 », ou le jour seul quand l'heure n'est pas connue.
method(string) enJour(d: DateTime) { return d.longDate() + (if (d.hour + d.minute + d.second == 0) "" else " à ${d.clockTime()}"); }

private method(string) enTexte(d: DateTime?) { return if (d == null) "rien" else "${d}"; }

test "trouve la date dans un nom" {
    check(enTexte(dateDuNom("IMG_20261225_183005.jpg")) == "2026-12-25 18:30:05");
    check(enTexte(dateDuNom("PXL_20261225_183005123.jpg")) == "2026-12-25 18:30:05");
    check(enTexte(dateDuNom("20261225183005.jpg")) == "2026-12-25 18:30:05");
    check(enTexte(dateDuNom("IMG-20261225-WA0012.jpg")) == "2026-12-25 00:00:00");
    check(enTexte(dateDuNom("WhatsApp Image 2026-12-25 at 18.30.05 (1).jpeg")) == "2026-12-25 18:30:05");
    check(enTexte(dateDuNom("Capture d’écran du 2026-12-25 18-30-05.png")) == "2026-12-25 18:30:05");
    check(enTexte(dateDuNom("photo 3 du 2026-12-25.png")) == "2026-12-25 00:00:00");
    check(enTexte(dateDuNom("20261225_9912.jpg")) == "2026-12-25 00:00:00");
}

test "un numéro n'est pas une date" {
    for (let nom in ["DSC_0042.jpg", "FB_IMG_1609459200000.jpg", "20261345.jpg", "IMG_202612251.jpg", "2026-12_25.jpg", "2026-12-251.jpg", "vacances 2026.jpg", "18500101.jpg", ""]) {
        check(dateDuNom(nom) == null);
    }
}

test "classe par mois" {
    let photo = (nom: string) => Photo { chemin: "/p/${nom}", taille: 1, date: dateDuNom(fileName(nom)) };
    let r = parMois(["20261203.jpg", "b.jpg", "20250704.jpg", "20261101.jpg", "20261201.jpg", "a.jpg"].map(photo));
    check(r.map(x => "${x.titre} ${x.photos.map(p => p.nom()).join("+")}") == [
        "2026 20261203.jpg+20261201.jpg+20261101.jpg", "Décembre 20261203.jpg+20261201.jpg", "Novembre 20261101.jpg",
        "2025 20250704.jpg", "Juillet 20250704.jpg", "Sans date a.jpg+b.jpg"
    ]);
    check(parMois(["b/20261201.jpg", "c/20261201.jpg", "a/20261201.jpg"].map(photo))[1].photos.map(p => p.chemin).join(" ") == "/p/a/20261201.jpg /p/b/20261201.jpg /p/c/20261201.jpg");
    check(parMois([]).length == 0);
}

test "reconnaît une photo, et écrit son jour" {
    check(estUnePhoto("A.JPG") && !estUnePhoto(".a.jpg") && !estUnePhoto("jpg"));
    check(enJour(date(2026, 3, 1)) == "1er mars 2026" && enJour(date(2026, 12, 25, 18, 5, 0)) == "25 décembre 2026 à 18\u{A0}h\u{A0}05");
}
