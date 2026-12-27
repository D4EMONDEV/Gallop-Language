// Installe Gallop sous Windows. Ce programme emporte l'archive de « make windows-archive », et uninstall.exe, qui défera tout.
import place;
import system;
import zip;

let HELP = """
    Installe Gallop pour vous seul. Aucun droit particulier n'est nécessaire.

    Options :
      --prefix DOSSIER   installer ailleurs que dans AppData\\Local\\Programs\\Gallop
      --yes              ne poser aucune question, et répondre oui
      --no-vscode        ne pas installer l'extension de VS Code
      --no-path          ne pas ajouter ce dossier à « Path »
      --help             afficher ceci

    Pour retirer Gallop : uninstall.exe, dans son dossier, ou la liste des applications de Windows.

    """;

struct Setup {
    folder: string;
    hasCode: bool;          // s'occuper de VS Code
    hasPath: bool;          // et de Path
    version: string = readFile(inside("version"))!.trim();

    method install() {
        let before = notesOf(folder);
        let isFree = before != null || fileExists("${folder}/gallop.exe") || (listFolder(folder) ?? []).length == 0;
        if (!isFree) { throw SetupError { message: "${shown(folder)} contient déjà autre chose ; choisissez un nouveau dossier avec --prefix" }; }
        eraseOld();

        // LISEZMOI.txt explique comment faire à la main ce que fait ce programme.
        let archive = openZip(inside("gallop.zip"));
        let files = archive.names().filter(n => !n.endsWith("/") && n != "gallop/LISEZMOI.txt").map(n => n.replaceFirst("gallop/", ""));
        let all = files + [UNINSTALLER];
        let old = (before?.files ?? []).filter(f => !all.contains(f));      // ce que la version précédente avait en plus
        let now = Notes { version: version, files: all, hasExtension: before?.hasExtension ?? false, hasPath: before?.hasPath ?? false,
            isNewPath: before?.isNewPath ?? false, folders: newFolders(before?.folders ?? []) };
        save(now with { files: all + old });        // d'abord : une installation interrompue peut ainsi être retirée
        for (let f in files) { place(f, archive.read("gallop/${f}")!); }
        place(UNINSTALLER, readBytes(inside("uninstall.exe"))!);
        eraseFiles(folder, old);
        save(now);
        println("  ✓ la commande gallop, le guide et les exemples");
        list();

        let known = addPath(now);
        save(known);
        save(addExtension(known));
        tryIt();
    }

    // Ceux que l'installation va créer, en plus de ceux qu'une autre avant elle a créés.
    method(string[]) newFolders(known: string[]) {
        let all = known.copy();
        var d = folder;
        while (d != "" && !folderExists(d)) {
            if (!all.contains(d)) { all.push(d); }
            d = parentOf(d);
        }
        return all;
    }

    method save(n: Notes) { place(NOTES, (toJson(n, 2) + "\n").toBytes()); }

    // Met ce fichier à sa place d'un seul coup : un gallop en train de servir, à VS Code par exemple, n'est pas dérangé.
    method place(name: string, bytes: int[]) {
        let target = "${folder}/${name}";
        let temporary = "${target}.nouveau";
        if (createFolder(parentOf(target)) && writeBytes(temporary, bytes)) {
            if (replaceFile(temporary, target) || moveAway(target) && replaceFile(temporary, target)) { return; }
            deleteFile(temporary);
        }
        throw SetupError { message: "impossible d'écrire ${shown(target)} ; choisissez un autre dossier avec --prefix" };
    }

    // Dans la liste des applications de Windows, d'où l'on peut aussi le retirer.
    method list() {
        let size = (listAllFiles(folder) ?? []).map(f => fileSize(f) ?? 0).sum();
        let command = "\"${shown(folder)}\\${UNINSTALLER}\"";
        let about = ["DisplayName": "Gallop", "DisplayVersion": version.replaceFirst("Gallop ", ""), "Publisher": "D4EMONDEV",
            "InstallLocation": shown(folder), "UninstallString": command, "QuietUninstallString": command + " --yes",
            "URLInfoAbout": "https://github.com/D4EMONDEV/Gallop-Language"];
        for (let name, text in about) { writeSetting(APPLICATION, name, Setting { text: text }); }
        for (let name, n in ["EstimatedSize": size / 1024, "NoModify": 1, "NoRepair": 1]) { writeNumber(APPLICATION, name, n); }
    }

    // Un terminal ne trouve « gallop » que si son dossier est dans Path.
    method(Notes) addPath(n: Notes) {
        if (!hasPath) { return n; }
        let old = readSetting(VARIABLES, "Path");
        let path = old ?? Setting { text: "", kind: WITH_NAMES };
        if (!hasFolder(path.text, folder)) {
            writeSetting(VARIABLES, "Path", path with { text: withFolder(path.text, folder) });
            tellPrograms();
        }
        println("  ✓ « gallop » est connu des terminaux que vous ouvrirez");
        let other = (getEnv("PATH") ?? "").split(';').map(d => plain(d)).find(d => d != "" && fileExists("${d}/gallop.exe"));
        if (other != null && other.toLower() != folder.toLower()) { println("  ! un autre gallop passe avant celui-ci : ${shown(other)}\\gallop.exe"); }
        return n with { hasPath: n.hasPath || !hasFolder(path.text, folder), isNewPath: n.isNewPath || old == null };
    }

    method(Notes) addExtension(n: Notes) {
        if (!hasCode) { return n; }
        let file = "${folder}/gallop.vsix";
        if (findCode() == null) {
            println("  - VS Code n'a pas été trouvé ; l'extension est dans ${shown(file)}");
            return n;
        }
        if (codeAccepts(["--install-extension", shown(file), "--force"])) {
            println("  ✓ l'extension de VS Code ; relancez-le s'il est ouvert");
            return n with { hasExtension: true };
        }
        println("  ! VS Code a refusé l'extension ; elle est dans ${shown(file)}");
        return n;
    }

    // Un vrai programme : s'il ne se lance pas, autant le savoir tout de suite.
    method tryIt() {
        let work = createTempFolder() ?? return;
        writeFile("${work}/essai.gp", "method main() { println(\"tout va bien\"); }\n");
        runInto("${work}/sortie", "${folder}/gallop.exe", ["run", "${work}/essai.gp"]);
        let said = (readFile("${work}/sortie") ?? "").trim();
        deleteWholeFolder(work);
        if (said == "tout va bien") {
            println("  ✓ un premier programme, compilé et lancé pour essayer\n");
        } else {
            println("\nGallop est installé, mais ne peut pas encore lancer un programme. Un antivirus l'en empêche peut-être :\n\n${said}\n");
        }
        println("Pour commencer, ouvrez un nouveau terminal :\n");
        println("    gallop new bonjour      crée un premier projet");
        println("    cd bonjour");
        println("    gallop run              le lance\n");
        println("Pour apprendre : ${shown(folder)}\\docs\\guide.md");
        println("Pour retirer Gallop : ${shown(folder)}\\${UNINSTALLER}, ou la liste des applications de Windows");
    }
}

method(int) main(args: string[]) {
    var prefix: string? = null;
    var isYes = false;
    var hasCode = true;
    var hasPath = true;
    var i = 0;
    while (i < args.length) {
        match (args[i]) {
            "--help", "-h", "/?" => { printf(HELP); return 0; }
            "--yes", "-y" => { isYes = true; }
            "--no-vscode" => { hasCode = false; }
            "--no-path" => { hasPath = false; }
            "--prefix" => {
                i++;
                if (i == args.length || args[i] == "") { return fail("« --prefix » doit être suivi d'un dossier"); }
                prefix = args[i];
            }
            else => {
                if (!args[i].startsWith("--prefix=")) { return fail("option inconnue « ${args[i]} » ; --help montre celles qui existent"); }
                prefix = args[i].replaceFirst("--prefix=", "");
            }
        }
        i++;
    }
    let place = getEnv("LOCALAPPDATA");
    if (prefix == null && place == null) { return fail("la variable LOCALAPPDATA n'est pas définie ; choisissez un dossier avec --prefix"); }
    let folder = plain(prefix ?? "${place ?? ""}/Programs/Gallop");
    if (folder.length < 4 || folder[1] != ':' || folder[2] != '/' || folder.contains(";")) {
        return fail("--prefix attend un chemin complet, comme C:\\outils\\gallop, sans « ; »");
    }
    let setup = Setup { folder: folder, hasCode: hasCode, hasPath: hasPath };
    println("Installation de ${setup.version} dans ${shown(folder)}");
    if (!isYes) {
        if (!hasKeyboard()) { return fail("personne ne peut répondre ici ; ajoutez --yes pour installer sans question"); }
        if (!agrees("  ? Pour vous seul, sans droit particulier. Continuer ?")) { println("Rien n'a été installé."); return 0; }
    }
    try { setup.install(); } catch (e: SetupError) { return fail(e.message); } catch (e: ZipError) { return fail("ce fichier est abîmé ; téléchargez-le à nouveau"); }
    return 0;
}
