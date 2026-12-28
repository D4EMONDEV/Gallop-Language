// Des archives ZIP, celles que tous les ordinateurs savent ouvrir.
//
//     zipFolder("photos", "photos.zip");
//     unzip("photos.zip", "copie");
//
//     let archive = openZip("photos.zip");
//     for (let name in archive.names()) { println(name); }
//     archive.addText("lisez-moi.txt", "Bonjour");
//     archive.save("photos.zip");
import deflate;

// « message » dit quelle archive ou quel fichier ne va pas, et pourquoi.
exception ZipError { message: string; }

// Fait une archive de tout ce que contient ce dossier. Remplace celle qui porte déjà ce nom.
method zipFolder(folder: string, path: string) {
    let archive = Zip { };
    archive.addFolder("", folder);
    // Une ancienne archive du même nom, si elle est elle-même dans ce dossier, n'a pas à s'y trouver.
    if (let old = fullPath(path)) {
        let top = "${fullPath(folder)!}/";
        if (old.startsWith(top)) { archive.remove(old.substring(top.length)); }
    }
    archive.save(path);
}

// Range dans ce dossier tout ce que contient cette archive. Le dossier est créé au besoin, et les fichiers du même nom sont remplacés.
method unzip(path: string, folder: string) { openZip(path).extract(folder); }

// L'archive de ce fichier.
method(Zip) openZip(path: string) {
    let bytes = readBytes(path) ?? { throw ZipError { message: "impossible de lire ${path}" }; };
    try { return zipOf(bytes); }
    catch (e: ZipError) { throw ZipError { message: "${path} : ${e.message}" }; }
}

// Une archive déjà en mémoire, reçue par le réseau par exemple.
method(Zip) zipOf(bytes: int[]) {
    let archive = Zip { };
    archive.readAll(bytes);
    return archive;
}

private let FILE = 0x04034B50;              // ce qui commence chaque fichier, chaque ligne de la liste, et la fin
private let LINE = 0x02014B50;
private let FINISH = 0x06054B50;
private let FINISH_SIZE = 22;
private let IS_UTF8 = 0x800;
private let TOO_BIG = "une archive ne peut pas dépasser 4 Go, ni 65 535 fichiers";

private class Entry {
    let name: string;
    let date: DateTime;
    let size: int;
    let crc: int;
    let method_: int;                       // 0 : tel quel ; 8 : compressé par deflate
    let data: int[];                        // ce qu'il occupe dans l'archive
    let rights: int;                        // comme sous Linux ; 0 si l'archive ne le dit pas
    let isLocked: bool;
}

class Zip {
    private let entries: Entry[string] = [];

    // Les noms de ses fichiers, dans l'ordre. Un dossier finit par « / » ; une archive ne nomme pas toujours les siens.
    method(string[]) names() { return entries.keys(); }
    method(bool) contains(name: string) { return entries.contains(name); }

    // La taille de ce fichier une fois sorti, en octets, et la date de son dernier changement ; null s'il n'y est pas.
    method(int?) size(name: string) { return entries[name]?.size; }
    method(DateTime?) date(name: string) { return entries[name]?.date; }

    // Le contenu de ce fichier ; null s'il n'y est pas. Lance une ZipError s'il est abîmé, ou protégé par un mot de passe.
    method(int[]?) read(name: string) {
        let e = entries[name] ?? return null;
        if (e.isLocked) { throw ZipError { message: "« ${name} » est protégé par un mot de passe" }; }
        if (e.method_ != 0 && e.method_ != 8) { throw ZipError { message: "« ${name} » est compressé d'une façon inconnue ici (numéro ${e.method_})" }; }
        try {
            let bytes = if (e.method_ == 0) e.data.copy() else inflate(e.data, 0, e.size);
            if (bytes.length == e.size && crc32(bytes) == e.crc) { return bytes; }
        } catch (error: DeflateError) { }
        throw ZipError { message: "« ${name} » est abîmé" };
    }
    // De même pour un texte ; null aussi s'il n'en est pas un.
    method(string?) text(name: string) { return read(name)?.toText(); }

    // Ajoute un fichier, ou remplace celui qui a ce nom. « images/chat.png » est dans un dossier.
    method add(name: string, bytes: int[], date: DateTime) {
        checkName(name);
        let small = deflate(bytes);
        let isSmaller = small.length < bytes.length;
        entries[name] = Entry { name: name, date: date, size: bytes.length, crc: crc32(bytes), method_: if (isSmaller) 8 else 0,
            data: if (isSmaller) small else bytes.copy(), rights: 0x81A4, isLocked: false };
    }
    method add(name: string, bytes: int[]) { add(name, bytes, now()); }
    method addText(name: string, text: string) { add(name, text.toBytes()); }

    // Ajoute un fichier du disque, avec sa date et le droit de le lancer.
    method addFile(name: string, path: string) {
        let bytes = readBytes(path) ?? { throw ZipError { message: "impossible de lire ${path}" }; };
        add(name, bytes, fileDate(path) ?? now());
        if (isExecutable(path)) { entries[name] = entries[name]! with { rights: 0x81ED }; }
    }
    // Ajoute tout ce que contient ce dossier, sous ce nom : "" pour le mettre au début de l'archive.
    method addFolder(name: string, folder: string) {
        let start = if (name == "" || name.endsWith("/")) name else "${name}/";
        let files = listAllFiles(folder) ?? { throw ZipError { message: "impossible de lire le dossier ${folder}" }; };
        let from = if (folder.endsWith("/")) folder.length else folder.length + 1;
        for (let path in files) { addFile(start + path.substring(from), path); }
        for (let empty in emptyFolders(if (from == folder.length) folder.substring(0, from - 1) else folder, files)) { addEmpty("${start}${empty.substring(from)}/", fileDate(empty) ?? now()); }
    }

    private method addEmpty(name: string, date: DateTime) {
        entries[name] = Entry { name: name, date: date, size: 0, crc: 0, method_: 0, data: [], rights: 0x41ED, isLocked: false };
    }

    // Retire ce fichier. false s'il n'y était pas.
    method(bool) remove(name: string) {
        let isThere = entries.contains(name);
        entries.remove(name);
        return isThere;
    }

    // Sort tout dans ce dossier, avec les mêmes dates. Rien n'est écrit si un nom mènerait ailleurs.
    method extract(folder: string) {
        for (let name in names()) { checkName(name); }
        if (!createFolder(folder)) { throw ZipError { message: "impossible de créer le dossier ${folder}" }; }
        for (let name, e in entries) {
            let path = "${folder}/${name}";
            if (!createFolder(above(path))) { throw ZipError { message: "impossible de créer le dossier ${above(path)}" }; }
            if (name.endsWith("/")) { continue; }
            if (!writeBytes(path, read(name)!)) { throw ZipError { message: "impossible d'écrire ${path}" }; }
            if ((e.rights & 0x49) != 0) { makeExecutable(path); }
            setFileDate(path, e.date);
        }
        // Un dossier change quand on y ajoute un fichier : sa date vient donc à la fin.
        for (let name, e in entries) { if (name.endsWith("/")) { setFileDate("${folder}/${name}", e.date); } }
    }

    // Écrit l'archive dans ce fichier. Il n'est remplacé qu'à la fin : un échec laisse l'ancien intact.
    method save(path: string) {
        let draft = "${path}.nouveau";
        if (!writeBytes(draft, toBytes()) || !replaceFile(draft, path)) {
            deleteFile(draft);
            throw ZipError { message: "impossible d'écrire ${path}" };
        }
    }

    // L'archive entière, pour l'envoyer par le réseau par exemple.
    method(int[]) toBytes() {
        let out: int[] = [];
        let list: int[] = [];
        for (let name, e in entries) {
            let start = out.length;
            let raw = name.toBytes();
            out.pushLittleInt(FILE, 4);
            describe(out, e, raw.length);
            out.pushAll(raw);
            out.pushAll(e.data);
            list.pushLittleInt(LINE, 4);
            list.pushLittleInt(0x314, 2);                           // faite comme sous Linux, au format 2.0
            describe(list, e, raw.length);
            list.pushAll([0; 6]);                                   // ni commentaire, ni autre partie, ni type
            list.pushLittleInt(e.rights << 16 | (if (name.endsWith("/")) 16 else 0), 4);
            list.pushLittleInt(start, 4);
            list.pushAll(raw);
            if (out.length + list.length > 0xFFFFFFF0) { throw ZipError { message: TOO_BIG }; }
        }
        if (entries.length >= 0xFFFF) { throw ZipError { message: TOO_BIG }; }
        let start = out.length;
        out.pushAll(list);
        out.pushLittleInt(FINISH, 4);
        out.pushLittleInt(0, 4);
        out.pushLittleInt(entries.length, 2);
        out.pushLittleInt(entries.length, 2);
        out.pushLittleInt(list.length, 4);
        out.pushLittleInt(start, 4);
        out.pushLittleInt(0, 2);
        return out;
    }

    private method describe(out: int[], e: Entry, nameLength: int) {
        out.pushLittleInt(20, 2);
        out.pushLittleInt(IS_UTF8 | (if (e.isLocked) 1 else 0), 2);
        out.pushLittleInt(e.method_, 2);
        let d = e.date;
        let year = max(1980, min(2107, d.year));                    // le format ne connaît que celles-là
        out.pushLittleInt(d.hour << 11 | d.minute << 5 | d.second / 2, 2);
        out.pushLittleInt(year - 1980 << 9 | d.month << 5 | d.day, 2);
        out.pushLittleInt(e.crc, 4);
        out.pushLittleInt(e.data.length, 4);
        out.pushLittleInt(e.size, 4);
        out.pushLittleInt(nameLength, 2);
        out.pushLittleInt(0, 2);
    }

    // Lit la liste, qui est à la fin.
    method readAll(bytes: int[]) {
        let finish = placeOfFinish(bytes) ?? { throw ZipError { message: "ce n'est pas une archive ZIP" }; };
        var count = bytes.littleIntAt(finish + 10, 2);
        var size = bytes.littleIntAt(finish + 12, 4);
        var declared = bytes.littleIntAt(finish + 16, 4);
        var end = finish;                                           // où s'arrête la liste
        // Le Zip64 redit la fin avec de plus grands nombres, juste avant elle.
        if (finish >= 76 && bytes.littleIntAt(finish - 20, 4) == 0x07064B50 && bytes.littleIntAt(finish - 76, 4) == 0x06064B50) {
            end = finish - 76;
            count = bytes.littleIntAt(end + 32, 8);
            size = bytes.littleIntAt(end + 40, 8);
            declared = bytes.littleIntAt(end + 48, 8);
        }
        let shift = end - size - declared;                          // un programme précède parfois l'archive
        var at = end - size;
        if (size < 0 || declared < 0 || at < 0 || shift < 0) { throw damagedZip(); }
        for (let k in 0..<count) {
            if (at + 46 > finish || bytes.littleIntAt(at, 4) != LINE) { throw damagedZip(); }
            let flags = bytes.littleIntAt(at + 8, 2);
            let nameEnd = at + 46 + bytes.littleIntAt(at + 28, 2);
            let next = nameEnd + bytes.littleIntAt(at + 30, 2) + bytes.littleIntAt(at + 32, 2);
            if (next > end) { throw damagedZip(); }
            let extra = bytes.slice(nameEnd, nameEnd + bytes.littleIntAt(at + 30, 2));
            let big = bigNumbers(extra, [bytes.littleIntAt(at + 24, 4), bytes.littleIntAt(at + 20, 4), bytes.littleIntAt(at + 42, 4)]);
            let packed = big[1];
            let start = shift + big[2];
            if (big.any(n => n < 0 || n > 1 << 48) || start + 30 > end || bytes.littleIntAt(start, 4) != FILE) { throw damagedZip(); }
            let from = start + 30 + bytes.littleIntAt(start + 26, 2) + bytes.littleIntAt(start + 28, 2);
            if (from + packed > end) { throw damagedZip(); }
            let name = nameOf(bytes.slice(at + 46, nameEnd), (flags & IS_UTF8) != 0);
            let isLinux = bytes[at + 5] == 3 || bytes[at + 5] == 19;
            entries[name] = Entry { name: name, date: dateOf(bytes.littleIntAt(at + 14, 2), bytes.littleIntAt(at + 12, 2)), size: big[0],
                crc: bytes.littleIntAt(at + 16, 4), method_: bytes.littleIntAt(at + 10, 2), data: bytes.slice(from, from + packed),
                rights: if (isLinux) bytes.littleIntAt(at + 40, 2) else 0, isLocked: (flags & 1) != 0 };
            at = next;
        }
    }
}

// Un nombre qui ne tient pas sur 4 octets est rangé à part, dans l'ordre : la taille, la place occupée, puis le début.
private method(int[]) bigNumbers(extra: int[], numbers: int[]) {
    var at = 0;
    while (at + 4 <= extra.length) {
        let end = at + 4 + extra.littleIntAt(at + 2, 2);
        if (extra.littleIntAt(at, 2) == 1 && end <= extra.length) {
            at += 4;
            for (let i, n in numbers) { if (n == 0xFFFFFFFF && at + 8 <= end) { numbers[i] = extra.littleIntAt(at, 8); at += 8; } }
            return numbers;
        }
        at = end;
    }
    return numbers;
}

private method(ZipError) damagedZip() { return ZipError { message: "cette archive est abîmée" }; }

// Un nom qui sortirait du dossier où l'on extrait, comme « ../../photo.jpg », est refusé.
private method checkName(name: string) {
    let parts = name.replace("\\", "/").split('/');
    let isDrive = name.length > 1 && name[1] == ':' && name[0].toLower() >= 'a' && name[0].toLower() <= 'z';
    let isGood = name != "" && !isDrive && !name.contains("\u{0}") && parts[0] != "" && !parts.contains("..") && !name.contains("\\");
    if (!isGood) { throw ZipError { message: "« ${name} » n'est pas un nom permis dans une archive" }; }
}

// Le dossier de ce fichier, ou celui qui contient ce dossier : ce qui précède la dernière « / ».
private method(string) above(path: string) { return path.substring(0, path.lastIndexOf('/') ?? 0); }

private method(int?) placeOfFinish(bytes: int[]) {
    if (bytes.length < FINISH_SIZE) { return null; }
    let last = bytes.length - FINISH_SIZE;
    for (let at in last..max(0, last - 0xFFFF) by -1) {             // un commentaire peut la suivre
        if (bytes[at] == 0x50 && bytes.littleIntAt(at, 4) == FINISH && at + FINISH_SIZE + bytes.littleIntAt(at + 20, 2) <= bytes.length) { return at; }
    }
    return null;
}

// Les vieilles archives de Windows écrivent leurs noms avec les lettres du DOS.
private let DOS = "ÇüéâäàåçêëèïîìÄÅÉæÆôöòûùÿÖÜ¢£¥₧ƒáíóúñÑªº¿⌐¬½¼¡«»░▒▓│┤╡╢╖╕╣║╗╝╜╛┐└┴┬├─┼╞╟╚╔╩╦╠═╬╧╨╤╥╙╘╒╓╫╪┘┌█▄▌▐▀αßΓπΣσµτΦΘΩδ∞φε∩≡±≥≤⌠⌡÷≈°∙·√ⁿ²■\u{A0}";

private method(string) nameOf(raw: int[], isUtf8: bool) {
    let name = raw.toText();
    if (name != null) { return if (isUtf8) name else name.replace("\\", "/"); }
    return raw.map(b => if (b < 128) char(b) else DOS[b - 128]).map(c => "${c}").join("").replace("\\", "/");
}

private method(DateTime) dateOf(day: int, time: int) {
    let year = 1980 + (day >> 9);
    let text = "${year}-${(day >> 5 & 15).alignRight(2, '0')}-${(day & 31).alignRight(2, '0')}";
    let clock = "${(time >> 11).alignRight(2, '0')}:${(time >> 5 & 63).alignRight(2, '0')}:${(2 * (time & 31)).alignRight(2, '0')}";
    return "${text} ${clock}".toDate() ?? text.toDate() ?? date(1980, 1, 1);
}

// Les sous-dossiers où il n'y a rien : aucun fichier ne les ferait apparaître dans l'archive.
private method(string[]) emptyFolders(folder: string, files: string[]) {
    let used: bool[string] = [];
    for (let path in files) { used[above(path)] = true; }
    let empty: string[] = [];
    collectEmpty(folder, used, empty, true);
    return empty;
}
private method collectEmpty(folder: string, used: bool[string], empty: string[], isTop: bool) {
    var hasFolder = false;
    let real = fullPath(folder);
    for (let name in listFolder(folder) ?? []) {
        let path = "${folder}/${name}";
        if (!folderExists(path) || real != null && fullPath(path) != "${real}/${name}") { continue; }       // un lien n'est pas suivi
        hasFolder = true;
        collectEmpty(path, used, empty, false);
    }
    if (!isTop && !hasFolder && !used.contains(folder)) { empty.push(folder); }
}

// --- Tests ---

private method(string) refusal(action: () => void) {
    try { action(); } catch (e: ZipError) { return e.message; }
    return "accepté";
}

test "ce qu'on y range en ressort pareil" {
    let archive = Zip { };
    let long = "Bonjour tout le monde. ".alignLeft(5000, '!');
    archive.addText("été/lisez-moi.txt", long);
    archive.add("vide", []);
    archive.add("octets", [0, 255, 1], date(2024, 2, 29, 23, 59, 58));
    let bytes = archive.toBytes();
    check(bytes.length < 600);
    let again = zipOf(bytes);
    check(again.names() == ["été/lisez-moi.txt", "vide", "octets"]);
    check(again.text("été/lisez-moi.txt") == long && again.size("été/lisez-moi.txt") == 5000);
    check(again.read("vide") == [] && again.read("octets") == [0, 255, 1] && again.read("absent") == null && again.text("octets") == null);
    check(again.date("octets") == date(2024, 2, 29, 23, 59, 58));
    check(again.remove("vide") && !again.remove("vide") && zipOf(again.toBytes()).names().length == 2);
}

test "refuse ce qui est abîmé, ou dangereux" {
    let archive = Zip { };
    archive.addText("a.txt", "bonjour bonjour bonjour bonjour");
    let bytes = archive.toBytes();
    check(refusal(() => { zipOf([1, 2, 3]); }) == "ce n'est pas une archive ZIP" && refusal(() => { zipOf([]); }) == "ce n'est pas une archive ZIP");
    let changed = bytes.copy();
    changed[37] = changed[37] ^ 1;
    check(refusal(() => { zipOf(changed).read("a.txt"); }) == "« a.txt » est abîmé");
    let cut = bytes.slice(10, bytes.length);
    check(refusal(() => { zipOf(cut); }) == "cette archive est abîmée");
    for (let name in ["../a", "/a", "a/../../b", "", "C:/a", "a\\b"]) { check(refusal(() => archive.addText(name, "")) == "« ${name} » n'est pas un nom permis dans une archive"); }
    // Un nom dangereux dans une archive faite ailleurs : rien n'est écrit.
    let folder = createTempFolder()!;
    archive.addText("bbb.txt", "");
    let bad = archive.toBytes().map(b => if (b == 98) 46 else b);         // « bbb.txt » devient « ....txt »
    check(zipOf(bad).names().contains("....txt"));
    let worse = Zip { };
    worse.addText("xx/yy.txt", "");
    let escaping = zipOf(worse.toBytes().map(b => if (b == 120) 46 else b));       // « ../yy.t.t »
    check(refusal(() => escaping.extract("${folder}/ici")) == "« ../yy.t.t » n'est pas un nom permis dans une archive");
    check(!folderExists("${folder}/ici"));
}

test "un dossier entier, aller et retour" {
    let folder = createTempFolder()!;
    createFolder("${folder}/photos/été/vide");
    writeFile("${folder}/photos/notes.txt", "à trier\n");
    writeFile("${folder}/photos/été/.cache", "x");
    writeFile("${folder}/photos/lance.bat", "exit 3\n");
    makeExecutable("${folder}/photos/lance.bat");
    for (let path in ["notes.txt", "lance.bat", "été/vide"]) { setFileDate("${folder}/photos/${path}", date(2024, 2, 29, 12, 30, 58)); }
    zipFolder("${folder}/photos", "${folder}/photos/tout.zip");
    zipFolder("${folder}/photos/", "${folder}/photos/tout.zip");            // l'ancienne archive n'est pas dans la nouvelle
    check(openZip("${folder}/photos/tout.zip").names() == ["lance.bat", "notes.txt", "été/.cache", "été/vide/"]);
    unzip("${folder}/photos/tout.zip", "${folder}/copie/ici");
    check(readFile("${folder}/copie/ici/notes.txt") == "à trier\n" && folderExists("${folder}/copie/ici/été/vide"));
    check(isExecutable("${folder}/copie/ici/lance.bat") && !isExecutable("${folder}/copie/ici/notes.txt"));
    check(["notes.txt", "lance.bat", "été/vide"].all(p => fileDate("${folder}/copie/ici/${p}") == date(2024, 2, 29, 12, 30, 58)));
    check(refusal(() => { openZip("${folder}/absent.zip"); }) == "impossible de lire ${folder}/absent.zip");
    check(refusal(() => { openZip("${folder}/photos/notes.txt"); }) == "${folder}/photos/notes.txt : ce n'est pas une archive ZIP");
    check(refusal(() => zipFolder("${folder}/absent", "${folder}/a.zip")) == "impossible de lire le dossier ${folder}/absent");
}
