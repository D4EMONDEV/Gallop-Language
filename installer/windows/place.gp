// Ce que partagent l'installateur et le programme qui retire Gallop.
import system;

let NOTES = "installed.json";
let UNINSTALLER = "uninstall.exe";
let EXTENSION = "gallop.gallop";
let VARIABLES = "Environment";
let APPLICATION = "Software\\Microsoft\\Windows\\CurrentVersion\\Uninstall\\Gallop";     // la liste des applications, dans les réglages de Windows
private let OLD = "gallop-ancien-";

// Ce que l'installateur a fait, pour savoir quoi retirer.
struct Notes {
    version: string;
    files: string[];                // dans le dossier de Gallop
    hasExtension: bool = false;
    hasPath: bool = false;          // ce dossier a été ajouté à Path
    isNewPath: bool = false;        // qui n'existait pas
    folders: string[] = [];         // les dossiers qui n'existaient pas, y compris le sien
}

method(Notes?) notesOf(folder: string) {
    let text = readFile("${folder}/${NOTES}") ?? return null;
    try { return fromJson<Notes>(text); } catch (e: JsonError) { return null; }
}

// Des « / » partout, et C: plutôt que c: ; le contraire pour ce que l'on montre, ou que l'on donne à Windows.
method(string) plain(path: string) {
    let words = path.replace("\\", "/");
    let whole = if (words.length > 3 && words.endsWith("/")) words.substring(0, words.length - 1) else words;
    return if (whole.length > 1 && whole[1] == ':') whole.substring(0, 1).toUpper() + whole.substring(1) else whole;
}
method(string) shown(path: string) { return path.replace("/", "\\"); }

method(string) parentOf(path: string) {
    let at = path.lastIndexOf("/") ?? return "";
    return path.substring(0, at);
}

// --- La variable Path : des dossiers séparés par des « ; » ---

private method(bool) isSameFolder(a: string, b: string) { return plain(a.trim()).toLower() == plain(b).toLower(); }
method(bool) hasFolder(path: string, folder: string) { return path.split(';').any(d => isSameFolder(d, folder)); }
method(string) withFolder(path: string, folder: string) {
    if (hasFolder(path, folder)) { return path; }
    return path + (if (path == "" || path.endsWith(";")) "" else ";") + shown(folder);
}
method(string) withoutFolder(path: string, folder: string) { return path.split(';').filter(d => !isSameFolder(d, folder)).join(";"); }

// --- Un programme que l'on remplace ou que l'on retire pendant qu'il sert ---

// Windows refuse de l'effacer, mais accepte qu'il change de place : il attendra dans le dossier provisoire.
method(bool) moveAway(path: string) {
    let folder = plain(getEnv("TEMP") ?? return false);
    for (let i in 1..1000) {
        let place = "${folder}/${OLD}${i}.exe";
        if (!fileExists(place)) { return moveFile(path, place) && !fileExists(path); }
    }
    return false;
}

// Ceux d'une autre fois ne servent plus.
method eraseOld() {
    let folder = plain(getEnv("TEMP") ?? return);
    for (let name in listFolder(folder) ?? []) { if (name.startsWith(OLD) && name.endsWith(".exe")) { deleteFile("${folder}/${name}"); } }
}

method eraseFiles(folder: string, files: string[]) {
    for (let f in files) {
        let path = "${folder}/${f}";
        if (!deleteFile(path) && fileExists(path)) { moveAway(path); }
        var inside = parentOf(f);
        while (inside != "" && deleteFolder("${folder}/${inside}")) { inside = parentOf(inside); }      // refusé s'il contient encore quelque chose
    }
}

// --- VS Code ---

method(string?) findCode() {
    let folders = (getEnv("PATH") ?? "").split(';') + ["${getEnv("LOCALAPPDATA") ?? ""}/Programs/Microsoft VS Code/bin"];
    return folders.filter(d => d != "").map(d => "${plain(d)}/code.cmd").find(f => fileExists(f));
}

// Cette commande de VS Code réussit-elle ? Rien de ce qu'elle dit ne s'affiche.
method(bool) codeAccepts(args: string[]) {
    let code = findCode() ?? return false;
    let folder = createTempFolder() ?? return false;
    let answer = runInto("${folder}/sortie", code, args);
    deleteWholeFolder(folder);
    return answer == 0;
}

// Oui, non, ou Entrée pour oui.
method(bool) agrees(question: string) {
    let answer = (readLine("${question} [O/n] ") ?? "n").trim().toLower();
    return ["", "o", "oui", "y", "yes"].contains(answer);
}

method(int) fail(message: string) {
    eprintln("gallop : ${message}");
    return 1;
}

test "range un dossier dans Path, et l'en retire" {
    let mien = "C:/Users/Zoé/AppData/Local/Programs/Gallop";
    check(withFolder("", mien) == "C:\\Users\\Zoé\\AppData\\Local\\Programs\\Gallop");
    check(withFolder("%USERPROFILE%\\bin;D:\\outils", mien) == "%USERPROFILE%\\bin;D:\\outils;" + shown(mien));
    check(withFolder("D:\\outils;", mien) == "D:\\outils;" + shown(mien));
    check(withFolder("c:\\users\\zoé\\appdata\\local\\programs\\gallop\\;D:\\x", mien) == "c:\\users\\zoé\\appdata\\local\\programs\\gallop\\;D:\\x");
    check(withoutFolder("A;" + shown(mien) + ";B;;", mien) == "A;B;;");
    check(withoutFolder(shown(mien), mien) == "" && withoutFolder("A;B", mien) == "A;B");
}

test "simplifie un chemin" {
    check(plain("c:\\jeux\\") == "C:/jeux" && plain("C:\\") == "C:/" && shown("C:/a/b") == "C:\\a\\b");
    check(parentOf("a/b/c") == "a/b" && parentOf("a") == "");
}
