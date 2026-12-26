// Les vrais programmes du dossier applications/, sans écran.
//
// usage : gallop run tests/applications.gp COMPILATEUR [--ecrire]
//
//   1. chaque projet : gallop check, puis gallop test ; la première fois, gallop télécharge leurs paquets
//   2. tests/applications/budget.gp et photos.gp jouent chacun une séance au clavier et à la souris ; la sortie attendue est dans
//      budget.txt et photos.txt (--ecrire les refait)
//   3. la ligne de commande de « Mon budget », avec un dossier personnel vide, un relevé et des fichiers abîmés
//   4. celle de « Mes photos », avec quelques fausses photos
import launch;

let SCENE = """
    name = "seance"
    version = "1.0.0"

    [packages]
    budget = { path = "../budget" }
    photos = { path = "../photos" }
    elements = { git = "https://github.com/D4EMONDEV/gallop-elements", version = "1.0.0" }
    french = { git = "https://github.com/D4EMONDEV/gallop-french", version = "1.0.0" }
    paths = { git = "https://github.com/D4EMONDEV/gallop-paths", version = "1.0.0" }

    """;

// Le choix d'un fichier : au lieu du système, un faux « zenity » répond ce que contient le fichier REPONSE.
let ZENITY = """
    #!/bin/sh
    [ "$1" = "--version" ] && { echo 4.0; exit 0; }
    R=$(cat "$REPONSE")
    [ -n "$R" ] && echo "$R"

    """;

// La corbeille du bureau : au lieu de la vraie, un dossier.
let GIO = """
    #!/bin/sh
    [ "$1 $2" = "trash --" ] && mv "$3" "$(mktemp -d "$CORBEILLE/XXXXXX")"

    """;

let STATEMENT = "Date;Libellé;Montant\n24/12/2026;Marché;-42,50\n01/12/2026;Salaire;1 850,00\nquoi\n";

// Ce que « Mon budget » garde d'une opération, relu sans passer par son propre code.
struct Saved {
    date: string;
    libelle: string;
    centimes: int;
    mois: int? as "chaque-mois" = null;
}

struct SavedBudget { operations: Saved[]; }

struct Folder { dossier: string? = null; }

class Checks {
    var count: int = 0;
    var failed: int = 0;

    method check(name: string, expected: string, got: string) {
        count++;
        if (expected == got) { return; }
        failed++;
        println("ÉCHEC ${name}\n    attendu : ${indented(expected)}\n    obtenu  : ${indented(got)}");
    }

    method ended(name: string, expected: string, o: Outcome) { check(name, "code 0\n${expected}", shown(o)); }
    method refused(name: string, expected: string, o: Outcome) { check(name, "code 1\n${expected}", shown(o)); }
}

method(string) shown(o: Outcome) { return "code ${o.code}\n${o.out}"; }

method(bool) hasLibraries() {
    let known = Launch { command: ["sh", "-c", "PATH=\"$PATH:/sbin:/usr/sbin\" ldconfig -p"] }.run().out;
    return known.contains("libSDL3.so.0") && known.contains("libpng16.so.16");
}

method(int) main(args: string[]) {
    let words = args.filter(a => !a.startsWith("--"));
    if (words.length == 0) {
        eprintln("usage : gallop run tests/applications.gp compilateur [--ecrire]");
        return 2;
    }
    if (!hasLibraries()) {
        println("SDL 3 ou libpng manque : les applications ne sont pas vérifiées");
        return 0;
    }
    let gallop = fullPath(words[0]) ?? words[0];
    let folder = createTempFolder()!;
    let checks = Checks { };
    var settings = [
        "NO_COLOR=1", "LC_ALL=C.UTF-8", "SDL_VIDEO_DRIVER=dummy", "SDL_AUDIO_DRIVER=dummy", "SDL_FILE_DIALOG_DRIVER=zenity",
        "DBUS_SESSION_BUS_ADDRESS=unix:path=/absent", "PATH=${folder}/faux:${getEnv("PATH") ?? ""}", "REPONSE=${folder}/reponse.txt", "CORBEILLE=${folder}/corbeille"
    ];
    let options = ["--leak-check"];
    // Les réglages de l'utilisateur ne comptent pas.
    for (let name in ["XDG_DATA_HOME", "XDG_CONFIG_HOME", "XDG_RUNTIME_DIR", "XDG_CURRENT_DESKTOP"]) {
        settings.insert(0, name);
        settings.insert(0, "-u");
    }
    let run = (command: string[], place: string) =>
        Launch { command: command, folder: place, settings: settings, isMixed: true, seconds: 300 }.run();
    let build = (output: string, place: string) => run([gallop, "build", "-o", output] + options, place);

    createFolder("${folder}/faux");
    writeFile("${folder}/faux/zenity", ZENITY);
    writeFile("${folder}/faux/gio", GIO);
    for (let program in ["zenity", "gio"]) { makeExecutable("${folder}/faux/${program}"); }
    createFolder("${folder}/corbeille");
    let projects = listFolder("applications")!.filter(p => fileExists("applications/${p}/gallop.toml"));
    for (let p in projects) { runProgram("cp", ["-r", "applications/${p}", folder]); }
    for (let p in projects) {
        checks.ended("${p} : gallop check", "", run([gallop, "check"], "${folder}/${p}"));
        let r = run([gallop, "test"] + options, "${folder}/${p}");
        checks.check("${p} : gallop test", "", if (r.code == 0) "" else shown(r));
    }

    // Une séance entière de chaque programme.
    let play = (name: string) => {
        let scene = "${folder}/seance-${name}";
        createFolder(scene);
        writeFile("${scene}/gallop.toml", SCENE);
        // Les paquets de « Mon budget », déjà là : rien n'est téléchargé.
        for (let part in ["packages", "gallop.lock"]) { runProgram("cp", ["-r", "${folder}/budget/${part}", scene]); }
        copyFile("tests/applications/${name}.gp", "${scene}/main.gp");
        copyFile("tests/fenetre/pousse.gp", "${scene}/pousse.gp");
        writeFile("${folder}/reponse.txt", "");
        checks.ended("la séance de ${name} se construit", "", build("${folder}/joue-${name}", scene));
        let played = run(["${folder}/joue-${name}", scene], folder);
        if (args.contains("--ecrire")) { writeFile("tests/applications/${name}.txt", played.out); }
        checks.check("la séance de ${name} se termine", "0", "${played.code}");
        let wanted = readFile("tests/applications/${name}.txt")!.split('\n');
        let got = played.out.split('\n');
        for (let i in 0..<max(wanted.length, got.length)) {
            checks.check("${name}.txt, ligne ${i + 1}", if (i < wanted.length) wanted[i] else "(rien)", if (i < got.length) got[i] else "(rien)");
        }
    };
    play("budget");
    play("photos");
    checks.check("dans la corbeille", "11", "${(listFolder("${folder}/corbeille") ?? []).length}");

    // La ligne de commande.
    let program = "${folder}/mon-budget";
    checks.ended("budget se construit", "", build(program, "${folder}/budget"));
    let home = "${folder}/maison";
    createFolder(home);
    writeFile("${home}/releve.csv", STATEMENT);
    settings.push("HOME=${home}");
    let ask = (words: string[]) => run([program] + words, home);
    let path = "${home}/.local/share/budget/budget.json";
    checks.refused("sans relevé", "Il faut un fichier : importer releve.csv\n", ask(["importer"]));
    checks.refused("relevé absent", "Impossible de lire absent.csv\n", ask(["importer", "absent.csv"]));
    checks.ended("importer", "2 opérations ajoutées, 0 déjà là, lignes incomprises : 4\n", ask(["importer", "releve.csv"]));
    checks.ended("importer deux fois", "0 opération ajoutée, 2 déjà là, lignes incomprises : 4\n", ask(["importer", "releve.csv"]));
    let before = readFile(path) ?? "{\"operations\": []}";
    let budget = fromJson<SavedBudget>(before);
    checks.check("le fichier", "2026-12-24 -4250, 2026-12-01 185000",
        budget.operations.map(o => "${o.date.substring(0, 10)} ${o.centimes}").join(", "));
    checks.ended("exporter", "2 opérations écrites dans tout.csv.\n", ask(["exporter", "tout.csv"]));
    checks.check("le relevé", "date;libellé;montant;catégorie\n01/12/2026;Salaire;1850,00;Autres revenus\n24/12/2026;Marché;-42,50;Autres dépenses\n",
        readFile("${home}/tout.csv") ?? "");
    checks.refused("exporter ailleurs", "tout.csv existe déjà.\n", ask(["exporter", "tout.csv"]));
    checks.check("inconnu", "1", "${ask(["bonjour"]).code}");
    let blind = run(["env", "SDL_VIDEO_DRIVER=absent", program], home);
    checks.check("sans écran", "1 true", "${blind.code} ${blind.out.startsWith("Pas de fenêtre : impossible d'ouvrir une fenêtre")}");

    // Ouvre la fenêtre une seconde, puis arrête le programme : ce qu'il a fait doit déjà être dans le fichier.
    let opened = (words: string[]) => shown(run(["timeout", "1", program] + words, home));
    checks.check("l'exemple", "code 124\n", opened(["exemple"]));
    checks.check("l'exemple ne garde rien", before, readFile(path) ?? "");
    let rent = "{\"date\": \"2026-01-31T00:00:00\", \"libelle\": \"Loyer\", \"categorie\": \"Autres dépenses\", \"centimes\": -100, \"chaque-mois\": 31}, ";
    writeFile(path, before.replaceFirst("\"operations\": [", "\"operations\": [${rent}"));
    checks.check("ouvrir", "code 124\n", opened([]));
    let rents = fromJson<SavedBudget>(readFile(path)!).operations.filter(o => o.libelle == "Loyer");
    checks.check("le loyer revient", "2026-01-31 null, 2026-02-28 null, 2026-03-31 null",
        rents.slice(0, min(3, rents.length)).map(o => "${o.date.substring(0, 10)} ${if (let m = o.mois) "${m}" else "null"}").join(", "));
    checks.check("une seule fois", "31", rents.filter(o => o.mois != null).map(o => "${o.mois!}").join(", "));
    writeFile(path, "{");
    let spoiled = ask(["importer", "releve.csv"]);
    checks.check("fichier abîmé", "1 true {", "${spoiled.code} ${spoiled.out.contains("budget.json, ")} ${readFile(path) ?? ""}");

    // « Mes photos », sans fenêtre.
    let album = "${folder}/mes-photos";
    checks.ended("photos se construit", "", build(album, "${folder}/photos"));
    let look = (words: string[]) => run([album] + words, home);
    createFolder("${home}/vrac/bis");
    for (let name, text in ["20261225.jpg": "une", "bis/20261225.jpg": "deux", "bis/copie.jpg": "une", "sans.png": "trois", "notes.txt": "une"]) {
        writeFile("${home}/vrac/${name}", text);
    }
    checks.ended("doublons", "${home}/vrac/20261225.jpg\n    = ${home}/vrac/bis/copie.jpg\n4 photos, 1 en trop : 3 octets\n", look(["doublons", "vrac"]));
    checks.ended("ranger", "4 photos rangées\n", look(["ranger", "~/vrac", "Album"]));
    checks.ended("ranger deux fois", "4 photos étaient déjà à leur place\n", look(["ranger", "vrac/", "${home}/Album"]));
    checks.check("l'album", "2026-12/20261225 (2).jpg 2026-12/20261225.jpg copie.jpg sans.png",
        ((listFolder("${home}/Album/2026/2026-12") ?? []).map(n => "2026-12/${n}") + (listFolder("${home}/Album/Sans date") ?? [])).join(" "));
    checks.check("rien n'a bougé", "20261225.jpg bis notes.txt sans.png", (listFolder("${home}/vrac") ?? []).join(" "));
    checks.refused("ni dossier ni commande", "bonjour n'est pas un dossier.\n", look(["bonjour"]));
    checks.refused("ranger où ?", "Essayez : exemple, un dossier, doublons DOSSIER ou ranger DOSSIER DESTINATION\n", look(["ranger", "vrac"]));
    checks.refused("ranger nulle part", "Essayez : exemple, un dossier, doublons DOSSIER ou ranger DOSSIER DESTINATION\n", look(["ranger", "vrac", ""]));
    checks.refused("ranger dans un fichier", "Impossible de créer le dossier ${home}/vrac/sans.png\n", look(["ranger", "vrac", "vrac/sans.png"]));
    checks.ended("aucun doublon", "2 photos, aucune en double\n", look(["doublons", "Album/2026"]));
    checks.refused("dossier absent", "${home}/absent n'est pas un dossier.\n", look(["doublons", "${home}/absent"]));
    checks.check("ouvrir des photos", "code 124\n", shown(run(["timeout", "1", album, "vrac"], home)));
    checks.check("le dossier est retenu", "${home}/vrac", fromJson<Folder>(readFile("${home}/.local/share/photos/reglages.json") ?? "{}").dossier ?? "");

    erase(folder);
    println("applications : ${checks.count - checks.failed}/${checks.count} vérifications");
    return if (checks.failed > 0) 1 else 0;
}
