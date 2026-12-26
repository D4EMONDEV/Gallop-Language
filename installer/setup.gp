// Installe Gallop, ou le retire. Ce programme voyage dans l'installateur que fabrique installer/pack.gp ; installer/start.sh l'en
// sort et le lance. Une copie reste avec Gallop, pour pouvoir le retirer.

let HELP = """
    Installe Gallop pour vous seul, dans votre dossier personnel. Aucun droit particulier n'est nécessaire.

    Options :
      --prefix DOSSIER   installer ailleurs que dans ~/.local ; pour tout le monde : sudo sh ... --prefix /usr/local
      --yes              ne poser aucune question, et répondre oui
      --no-vscode        ne pas installer l'extension de VS Code
      --uninstall        retirer Gallop, et tout ce que cet installateur a ajouté
      --help             afficher ceci

    """;

let MARK = "# ajouté par Gallop";       // à la fin de la ligne ajoutée à ~/.bashrc
let EXTENSION = "gallop.gallop";
let FOLDER = "share/gallop";
let NOTES = "share/gallop/installed.json";

// Ce que l'installateur a fait, pour savoir quoi retirer.
struct Notes {
    version: string;
    files: string[];                // par rapport au dossier choisi
    hasExtension: bool = false;
    profile: string? = null;        // le fichier où une ligne a été ajoutée
    isNewProfile: bool = false;     // il n'existait pas
    folders: string[] = [];         // les dossiers qui n'existaient pas, hors de share/gallop
}

exception SetupError { message: string; }

struct Setup {
    from: string;           // le dossier déballé ; vide s'il s'agit de retirer Gallop
    prefix: string;
    home: string;
    isYes: bool;
    hasCode: bool;          // s'occuper de VS Code

    // --- Installer ---

    method install() {
        let version = (readFile("${from}/version") ?? "").trim();
        let before = notes();
        println("Installation de ${version} dans ${shown(prefix)}");
        let files = filesIn("${from}/files", "");
        let now = Notes { version: version, files: files, hasExtension: before?.hasExtension ?? false,
            profile: before?.profile, isNewProfile: before?.isNewProfile ?? false,
            folders: newFolders(before?.folders ?? []) };
        let old = (before?.files ?? []).filter(f => !files.contains(f));    // ce que la version précédente avait en plus
        save(now with { files: files + old });      // d'abord : une installation interrompue peut ainsi être retirée
        for (let f in files) { place("${from}/files/${f}", "${prefix}/${f}"); }
        erase(old);
        save(now);
        println("  ✓ la commande gallop, le guide et les exemples");

        save(addProfile(addExtension(now)));
        tryIt();
    }

    // Ceux que l'installation va créer, en plus de ceux qu'une autre avant elle a créés.
    method(string[]) newFolders(known: string[]) {
        let all = known.copy();
        for (let name in ["bin", "share"]) {
            var folder = "${prefix}/${name}";
            while (folder != "" && !folderExists(folder)) {
                if (!all.contains(folder)) { all.push(folder); }
                folder = parentOf(folder);
            }
        }
        return all;
    }

    // Met ce fichier à sa place d'un seul coup : un gallop en train de servir n'est pas dérangé.
    method place(source: string, target: string) {
        let temporary = "${target}.nouveau";
        deleteFile(temporary);
        if (!createFolder(parentOf(target)) || !copyFile(source, temporary) || !replaceFile(temporary, target)) {
            deleteFile(temporary);
            throw SetupError { message: "impossible d'écrire ${target} ; choisissez un autre dossier avec --prefix, ou vérifiez vos droits" };
        }
    }

    method(Notes) addExtension(n: Notes) {
        if (!hasCode) { return n; }
        if (!succeeds("command -v code", [])) {
            println("  - VS Code n'a pas été trouvé ; l'extension est dans ${shown(prefix)}/${FOLDER}/gallop.vsix");
            return n;
        }
        if (succeeds("code --install-extension \"$1\" --force", ["${prefix}/${FOLDER}/gallop.vsix"])) {
            println("  ✓ l'extension de VS Code ; relancez-le s'il est ouvert");
            return n with { hasExtension: true };
        }
        println("  ! VS Code a refusé l'extension ; elle est dans ${shown(prefix)}/${FOLDER}/gallop.vsix");
        return n;
    }

    // Le terminal ne trouve « gallop » que si son dossier est dans PATH.
    method(Notes) addProfile(n: Notes) {
        let bin = "${prefix}/bin";
        if ((getEnv("PATH") ?? "").split(':').contains(bin)) {
            let found = outputOf("command -v gallop", []).trim();
            if (found != "${bin}/gallop") { println("  ! un autre gallop passe avant celui-ci : ${found}"); }
            return n;
        }
        let line = "export PATH=\"${shorten(bin, "$HOME")}:$PATH\"";
        let shell = (getEnv("SHELL") ?? "").split('/').pop();
        let profile = match (shell) { "bash" => "${home}/.bashrc"; "zsh" => "${home}/.zshrc"; else => ""; };
        if (profile != "" && (readFile(profile) ?? "").contains("${line} ${MARK}")) {
            println("  - ouvrez un nouveau terminal pour que « gallop » y soit connu");
            return n;
        }
        if (profile == "" || !agrees("  ? Le terminal ne connaît pas encore ${shown(bin)}. Ajouter une ligne à ${shown(profile)} ?")) {
            println("  ! pour écrire « gallop » dans un terminal, ajoutez ${shown(bin)} à votre PATH :\n\n      ${line}\n");
            return n;
        }
        let isNew = !fileExists(profile);
        let text = readFile(profile) ?? "";
        if (!appendFile(profile, (if (text == "" || text.endsWith("\n")) "" else "\n") + "${line} ${MARK}\n")) {
            println("  ! impossible de modifier ${shown(profile)} ; ajoutez-y : ${line}");
            return n;
        }
        println("  ✓ une ligne dans ${shown(profile)} ; ouvrez un nouveau terminal pour qu'elle serve");
        return n with { profile: profile, isNewProfile: isNew };
    }

    // Ce chemin, sans le dossier personnel, qui est long et que l'on connaît.
    method(string) shown(path: string) { return shorten(path, "~"); }
    method(string) shorten(path: string, name: string) {
        return if (home != "" && (path == home || path.startsWith("${home}/"))) name + path.substring(home.length, path.length) else path;
    }

    // Oui, non, ou Entrée pour oui. Sans personne au clavier, seulement si --yes le dit.
    method(bool) agrees(question: string) {
        if (isYes) { return true; }
        if ((runProgram("test", ["-t", "0"]) ?? 1) != 0) { return false; }
        let answer = (readLine("${question} [O/n] ") ?? "n").trim().toLower();
        return ["", "o", "oui", "y", "yes"].contains(answer);
    }

    // Un vrai programme : il montre aussi ce qui manque, comme un compilateur C.
    method tryIt() {
        let folder = createTempFolder();
        if (folder == null) { return; }
        writeFile("${folder}/essai.gp", "method main() { println(\"tout va bien\"); }\n");
        let gallop = "${prefix}/bin/gallop";
        let said = outputOf("\"$1\" run \"$2\" 2>&1", [gallop, "${folder}/essai.gp"]).trim();
        deleteFile("${folder}/essai.gp");
        deleteFolder(folder);
        if (said == "tout va bien") {
            println("  ✓ un premier programme, compilé et lancé pour essayer\n");
        } else {
            println("\nGallop est installé, mais ne peut pas encore lancer un programme :\n\n${said}\n");
        }
        println("Pour commencer :\n");
        println("    gallop new bonjour      crée un premier projet");
        println("    cd bonjour");
        println("    gallop run              le lance\n");
        println("Pour apprendre : ${shown(prefix)}/${FOLDER}/docs/guide.md");
        println("Pour retirer Gallop : ${shown(prefix)}/${FOLDER}/uninstall");
    }

    // --- Retirer ---

    method uninstall() {
        let n = notes();
        if (n == null) { throw SetupError { message: "Gallop n'a pas été installé dans ${prefix} par cet installateur" }; }
        if (n.hasExtension && succeeds("code --uninstall-extension \"$1\"", [EXTENSION])) { println("  ✓ extension de VS Code retirée"); }
        if (let profile = n.profile) {      // peut-être un lien vers un autre fichier, qui doit le rester
            if (succeeds("sed -i \"/$1\\$/d\" \"$(readlink -f \"$2\")\"", [MARK, profile])) {
                if (n.isNewProfile && (readFile(profile) ?? "") == "") { deleteFile(profile); }
                println("  ✓ ligne retirée de ${shown(profile)}");
            } else {
                println("  ! retirez de ${shown(profile)} la ligne « ${MARK} »");
            }
        }
        erase(n.files);
        erase([NOTES]);
        let folders = n.folders.copy();
        folders.sortBy(d => -d.length);                 // le plus profond d'abord
        for (let d in folders) { deleteFolder(d); }     // refusé s'il contient encore quelque chose
        println("${n.version} est retiré de ${shown(prefix)}.");
    }

    // Efface ces fichiers, puis les dossiers de Gallop qui n'ont plus rien.
    method erase(files: string[]) {
        for (let f in files) {
            deleteFile("${prefix}/${f}");
            var folder = parentOf(f);
            while (folder.startsWith(FOLDER) && deleteFolder("${prefix}/${folder}")) { folder = parentOf(folder); }
        }
    }

    // --- Ce qui a déjà été installé ici ---

    method(Notes?) notes() {
        let text = readFile("${prefix}/${NOTES}");
        if (text == null) { return null; }
        try { return fromJson<Notes>(text); } catch (e: JsonError) { return null; }
    }

    method save(n: Notes) {
        let path = "${prefix}/${NOTES}";
        if (!createFolder(parentOf(path)) || !writeFile("${path}.nouveau", toJson(n, 2) + "\n") || !replaceFile("${path}.nouveau", path)) {
            throw SetupError { message: "impossible d'écrire ${path} ; choisissez un autre dossier avec --prefix, ou vérifiez vos droits" };
        }
    }
}

// Les fichiers de ce dossier et de ceux qu'il contient, par rapport à lui.
method(string[]) filesIn(root: string, folder: string) {
    let found: string[] = [];
    for (let name in listFolder("${root}/${folder}") ?? []) {
        let path = if (folder == "") name else "${folder}/${name}";
        if (folderExists("${root}/${path}")) { found.pushAll(filesIn(root, path)); } else { found.push(path); }
    }
    return found;
}

method(string) parentOf(path: string) {
    let name = path.split('/').pop();
    return if (name.length == path.length) "" else path.substring(0, path.length - name.length - 1);
}

// Cette commande du terminal réussit-elle ? Rien de ce qu'elle dit ne s'affiche.
method(bool) succeeds(command: string, args: string[]) { return inShell("{ ${command}; } > /dev/null 2>&1", args) == 0; }

method(int) inShell(command: string, args: string[]) {
    return runProgram("sh", ["-c", command, "sh"] + args) ?? 127;
}

// Ce qu'elle affiche.
method(string) outputOf(command: string, args: string[]) {
    let folder = createTempFolder();
    if (folder == null) { return ""; }
    let path = "${folder}/sortie";
    let words = args.slice(0, args.length);
    words.push(path);
    inShell("{ ${command}; } > \"$${args.length + 1}\"", words);
    let text = readFile(path) ?? "";
    deleteFile(path);
    deleteFolder(folder);
    return text;
}

method(int) main(args: string[]) {
    var from = "";
    var prefix: string? = null;
    var isYes = false;
    var hasCode = true;
    var isRemoving = false;
    var i = 0;
    while (i < args.length) {
        match (args[i]) {
            "--check" => return 0;          // start.sh vérifie qu'un programme peut se lancer d'ici
            "--help", "-h" => { printf(HELP); return 0; }
            "--yes", "-y" => { isYes = true; }
            "--no-vscode" => { hasCode = false; }
            "--uninstall" => { isRemoving = true; }
            "--prefix" => {
                i++;
                if (i == args.length || args[i] == "") { return fail("« --prefix » doit être suivi d'un dossier"); }
                prefix = args[i];
            }
            else => {
                if (args[i].startsWith("--from=")) { from = args[i].replaceFirst("--from=", ""); }
                else if (args[i].startsWith("--prefix=")) { prefix = args[i].replaceFirst("--prefix=", ""); }
                else { return fail("option inconnue « ${args[i]} » ; --help montre celles qui existent"); }
            }
        }
        i++;
    }
    let home = getEnv("HOME") ?? "";
    if (home == "" && prefix == null) { return fail("la variable HOME n'est pas définie ; choisissez un dossier avec --prefix"); }
    let chosen = prefix ?? "${home}/.local";
    let setup = Setup { from: from, prefix: absolute(chosen), home: home, isYes: isYes, hasCode: hasCode };
    try {
        if (isRemoving) { setup.uninstall(); } else { setup.install(); }
    } catch (e: SetupError) { return fail(e.message); }
    return 0;
}

// Le chemin complet de ce dossier, qui n'existe peut-être pas encore, sans « . », « .. » ni « // ».
method(string) absolute(path: string) {
    let kept: string[] = [];
    let full = if (path.startsWith("/")) path else "${outputOf("pwd", []).trim()}/${path}";
    for (let word in full.split('/')) {
        if (word == "..") { if (kept.length > 0) { kept.pop(); } }
        else if (word != "" && word != ".") { kept.push(word); }
    }
    return "/" + kept.join("/");
}

method(int) fail(message: string) {
    eprintln("gallop : ${message}");
    return 1;
}

test "sépare un chemin" {
    check(parentOf("a/b/c.txt") == "a/b" && parentOf("a") == "" && parentOf("/a") == "");
}

test "simplifie un chemin" {
    check(absolute("/a//b/./c/../d/") == "/a/b/d" && absolute("/") == "/" && absolute("/../a/..") == "/");
    check(absolute("a").endsWith("/a") && absolute("a").startsWith("/"));
}
