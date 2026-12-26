// Une photo, la date que l'on en connaît, et le classement par mois.
import exif;

struct Photo {
    chemin: string;
    taille: int;                // en octets
    date: DateTime?;

    method(string) nom() { return nomDe(chemin); }
}

let GENRES = ["jpg", "jpeg", "png", "gif", "webp", "heic", "heif", "avif", "bmp", "tif", "tiff", "dng", "cr2", "nef", "arw"];

method(bool) estUnePhoto(nom: string) { return !nom.startsWith(".") && GENRES.contains(extension(nom).toLower()); }

// Lit une photo, sauf ce qu'elle montre : sa taille, et la date qu'elle contient ou que dit son nom. null si elle est illisible.
// Un fichier vide n'est pas une photo ; surtout, un tube ou un appareil a l'air vide, et le lire attendrait pour toujours.
method(Photo?) photoDe(chemin: string) {
    let taille = fileSize(chemin);
    if (taille == null || taille == 0) { return null; }
    let prise = dateDePrise((place, nombre) => readBytes(chemin, place, nombre) ?? []);
    return Photo { chemin: chemin, taille: taille, date: prise ?? dateDuNom(nomDe(chemin)) };
}

// --- Chemins ---

method(string) nomDe(chemin: string) { return chemin.split('/').pop(); }

method(string) dossierDe(chemin: string) { return chemin.substring(0, max(0, chemin.length - nomDe(chemin).length - 1)); }

// Ce qui suit le dernier point, sans lui ; vide s'il n'y en a pas.
method(string) extension(nom: string) {
    let morceaux = nom.split('.');
    return if (morceaux.length < 2) "" else morceaux.pop();
}

// Le chemin tel qu'on le montre : « ~/Images ».
method(string) enCourt(chemin: string) {
    let maison = getEnv("HOME") ?? "";
    return if (maison != "" && (chemin == maison || chemin.startsWith("${maison}/"))) "~${chemin.substring(maison.length)}" else chemin;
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

let MOIS = ["Janvier", "Février", "Mars", "Avril", "Mai", "Juin", "Juillet", "Août", "Septembre", "Octobre", "Novembre", "Décembre"];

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
        rubriques.push(Rubrique { titre: MOIS[m.mois - 1], estMois: true, photos: parDate(groupes[m]!) });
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

// « 1 photo », « 12 photos », « 1 248 photos ».
method(string) compte(n: int, mot: string) { return "${enNombre(n)} ${mot.split(' ').map(m => if (n > 1) m + "s" else m).join(" ")}"; }

method(string) enNombre(n: int) {
    let chiffres = "${n}";
    var texte = "";
    for (let i, c in chiffres) {
        if (i > 0 && (chiffres.length - i) % 3 == 0) { texte += "\u{A0}"; }
        texte += "${c}";
    }
    return texte;
}

method(string) enOctets(n: int) {
    if (n < 1000) { return compte(n, "octet"); }
    for (let unite, nom in ["ko", "Mo", "Go"]) {
        let valeur = n / pow(1000.0, unite + 1);
        if (valeur < 999.5 || unite == 2) {
            return "${if (valeur < 9.95) "${round(valeur * 10) / 10.0}".replace(".", ",") else enNombre(round(valeur))}\u{A0}${nom}";
        }
    }
    return "";
}

method(string) enJour(d: DateTime) {
    let heure = if (d.hour + d.minute + d.second == 0) "" else " à ${d.hour}\u{A0}h\u{A0}${d.minute.alignRight(2, '0')}";
    return "${if (d.day == 1) "1er" else "${d.day}"} ${MOIS[d.month - 1].toLower()} ${d.year}${heure}";
}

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
    let photo = (nom: string) => Photo { chemin: "/p/${nom}", taille: 1, date: dateDuNom(nomDe(nom)) };
    let r = parMois(["20261203.jpg", "b.jpg", "20250704.jpg", "20261101.jpg", "20261201.jpg", "a.jpg"].map(photo));
    check(r.map(x => "${x.titre} ${x.photos.map(p => p.nom()).join("+")}") == [
        "2026 20261203.jpg+20261201.jpg+20261101.jpg", "Décembre 20261203.jpg+20261201.jpg", "Novembre 20261101.jpg",
        "2025 20250704.jpg", "Juillet 20250704.jpg", "Sans date a.jpg+b.jpg"
    ]);
    check(parMois(["b/20261201.jpg", "c/20261201.jpg", "a/20261201.jpg"].map(photo))[1].photos.map(p => p.chemin).join(" ") == "/p/a/20261201.jpg /p/b/20261201.jpg /p/c/20261201.jpg");
    check(parMois([]).length == 0);
}

test "chemins et nombres" {
    check(nomDe("/a/b.c.jpg") == "b.c.jpg" && dossierDe("/a/b.c.jpg") == "/a" && dossierDe("/b.jpg") == "" && dossierDe("b.jpg") == "");
    check(extension("b.c.JPG") == "JPG" && extension("rien") == "" && estUnePhoto("A.JPG") && !estUnePhoto(".a.jpg") && !estUnePhoto("jpg"));
    check(compte(1, "photo") == "1 photo" && compte(1248, "photo identique") == "1\u{A0}248 photos identiques" && compte(0, "photo") == "0 photo");
    check(enNombre(1234567) == "1\u{A0}234\u{A0}567");
    check(enOctets(999) == "999 octets" && enOctets(2048) == "2,0\u{A0}ko" && enOctets(14_000_000) == "14\u{A0}Mo" && enOctets(999_600) == "1,0\u{A0}Mo");
}
