// Les vrais programmes du dossier applications/, sans écran. Le registre, qui demande un serveur, a ses propres essais : tests/registre.py.
//
// usage : gallop run tests/applications.gp COMPILATEUR [--ecrire]
//
//   1. chaque projet : ses paquets, que gallop télécharge la première fois, gallop check, puis gallop test
//   2. tests/applications/budget.gp, photos.gp, maison.gp et echecs.gp jouent chacun une séance au clavier et à la souris ; la sortie attendue est
//      dans budget.txt, photos.txt, maison.txt et echecs.txt (--ecrire les refait)
//   3. la ligne de commande de « Mon budget », avec un dossier personnel vide, un relevé et des fichiers abîmés
//   4. celle de « Mes photos », avec quelques fausses photos
//   5. celle de « Ma maison » : son plan en image, et ses refus
//   6. celle de « Mes échecs » : un mat à trouver, un duel, une partie enregistrée et ses refus
//   7. celle de « Mon site », son aperçu tel que le demanderait un navigateur, et les liens de docs/, dont aucun ne doit être cassé
import launch;

// Suivi des paquets du programme.
let SCENE = """
    name = "seance"
    version = "1.0.0"

    [packages]

    """;

// Le choix d'un fichier : au lieu du système, un faux « zenity » répond ce que contient le fichier REPONSE.
let ZENITY = """
    #!/bin/sh
    [ "$1" = "--version" ] && { echo 4.0; exit 0; }
    R=$(cat "$REPONSE")
    [ -n "$R" ] && echo "$R"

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
        return if (getEnv("TOUT_VERIFIER") == null) 0 else 1;       // sur GitHub, rien ne doit être sauté
    }
    let gallop = fullPath(words[0]) ?? words[0];
    let folder = createTempFolder()!;
    let checks = Checks { };
    let settings = [
        "NO_COLOR=1", "LC_ALL=C.UTF-8", "SDL_VIDEO_DRIVER=dummy", "SDL_AUDIO_DRIVER=dummy", "SDL_FILE_DIALOG_DRIVER=zenity",
        "DBUS_SESSION_BUS_ADDRESS=unix:path=/absent", "PATH=${folder}/faux:${getEnv("PATH") ?? ""}", "REPONSE=${folder}/reponse.txt", "ADRESSE=${folder}/adresse.txt",
        "HOME=${folder}/foyer"          // et avec lui sa corbeille : celle de l'utilisateur ne doit rien recevoir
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
    makeExecutable("${folder}/faux/zenity");
    writeFile("${folder}/faux/xdg-open", "#!/bin/sh\necho \"$1\" > \"$ADRESSE\"\n");        // aucun navigateur ne doit s'ouvrir
    makeExecutable("${folder}/faux/xdg-open");
    createFolder("${folder}/foyer");
    let projects = listFolder("applications")!.filter(p => p != "registre" && fileExists("applications/${p}/gallop.toml"));
    for (let p in projects) { copyFolder("applications/${p}", "${folder}/${p}"); }
    for (let p in projects) {
        run([gallop, "packages"], "${folder}/${p}");                         // la première fois, il dit ce qu'il télécharge
        checks.ended("${p} : gallop check", "", run([gallop, "check"], "${folder}/${p}"));
        let r = run([gallop, "test"] + options, "${folder}/${p}");
        checks.check("${p} : gallop test", "", if (r.code == 0) "" else shown(r));
    }

    // Une séance entière de chaque programme.
    let play = (name: string) => {
        let scene = "${folder}/seance-${name}";
        createFolder(scene);
        let its = readFile("applications/${name}/gallop.toml")!.split("[packages]\n").last();
        // Un paquet rangé dans le dossier du programme se trouve maintenant à côté.
        let moved = its.replace("{ path = \"", "{ path = \"../${name}/");
        writeFile("${scene}/gallop.toml", "${SCENE}${name} = { path = \"../${name}\" }\n${moved}");
        // Ses paquets sont déjà là : rien n'est téléchargé.
        copyFolder("${folder}/${name}/packages", "${scene}/packages");
        copyFile("${folder}/${name}/gallop.lock", "${scene}/gallop.lock");
        copyFile("tests/applications/${name}.gp", "${scene}/main.gp");
        copyFile("tests/fenetre/pousse.gp", "${scene}/pousse.gp");
        writeFile("${folder}/reponse.txt", "");
        checks.ended("la séance de ${name} se construit", "", build("${folder}/joue-${name}", scene));
        let played = run(["${folder}/joue-${name}", scene], folder);
        if (args.contains("--ecrire")) { writeFile("tests/applications/${name}.txt", played.out); }
        checks.check("la séance de ${name} se termine", "0", "${played.code}");
        var wanted = readFile("tests/applications/${name}.txt")!.split('\n');
        var got = played.out.split('\n');
        // Sans Vulkan, ce qui est en 3D ne se vérifie pas ; sur GitHub, rien ne doit être sauté.
        if (getEnv("TOUT_VERIFIER") == null && got.any(l => l.startsWith("3D : absente"))) {
            println("Vulkan manque : la visite en 3D n'est pas vérifiée");
            wanted = wanted.filter(l => !l.startsWith("3D : "));
            got = got.filter(l => !l.startsWith("3D : "));
        }
        for (let i in 0..<max(wanted.length, got.length)) {
            checks.check("${name}.txt, ligne ${i + 1}", if (i < wanted.length) wanted[i] else "(rien)", if (i < got.length) got[i] else "(rien)");
        }
    };
    play("budget");
    play("photos");
    play("maison");
    play("echecs");
    checks.check("dans la corbeille", "11", "${(listFolder("${folder}/foyer/.local/share/Trash/files") ?? []).length}");

    // La ligne de commande.
    let program = "${folder}/mon-budget";
    checks.ended("budget se construit", "", build(program, "${folder}/budget"));
    let home = "${folder}/chez-moi";
    createFolder(home);
    writeFile("${home}/releve.csv", STATEMENT);
    settings.push("HOME=${home}");
    let ask = (words: string[]) => run([program] + words, home);
    let path = "${home}/.local/share/budget/budget.json";
    checks.refused("sans relevé", "Il manque RELEVE.\nimporter RELEVE\n", ask(["importer"]));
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
    checks.refused("ranger où ?", "Il manque DESTINATION.\nranger DOSSIER DESTINATION\n", look(["ranger", "vrac"]));
    checks.refused("ranger nulle part", "Il manque DESTINATION.\nranger DOSSIER DESTINATION\n", look(["ranger", "vrac", ""]));
    checks.refused("ranger dans un fichier", "Impossible de créer le dossier ${home}/vrac/sans.png\n", look(["ranger", "vrac", "vrac/sans.png"]));
    checks.ended("aucun doublon", "2 photos, aucune en double\n", look(["doublons", "Album/2026"]));
    checks.refused("dossier absent", "${home}/absent n'est pas un dossier.\n", look(["doublons", "${home}/absent"]));
    checks.check("ouvrir des photos", "code 124\n", shown(run(["timeout", "1", album, "vrac"], home)));
    checks.check("le dossier est retenu", "${home}/vrac", fromJson<Folder>(readFile("${home}/.local/share/photos/reglages.json") ?? "{}").dossier ?? "");

    // « Ma maison », sans fenêtre.
    let house = "${folder}/ma-maison";
    checks.ended("maison se construit", "", build(house, "${folder}/maison"));
    let draw = (words: string[]) => run([house] + words, home);
    checks.refused("pas encore de maison", "Vous n'avez pas encore dessiné de maison. « --maison exemple » se sert de celle d'exemple.\n", draw(["plan", "plan.png"]));
    checks.ended("le plan", "", draw(["plan", "plan.png", "--maison", "exemple"]));
    checks.check("son image", "true", "${(fileSize("${home}/plan.png") ?? 0) > 20000}");
    checks.refused("pas un .png", "« plan.jpg » doit finir par .png\n", draw(["plan", "plan.jpg", "--maison", "exemple"]));
    checks.refused("pas cette pièce", "Il n'y a pas de pièce « grenier ». Il y a : Salon, Cuisine, Bureau, Salle de bains, Entrée, Chambre.\n",
        draw(["photo", "a.png", "--maison", "exemple", "--piece", "grenier"]));
    checks.refused("pas une heure", "« 25h » n'est pas une heure, comme 16h30.\n", draw(["photo", "a.png", "--maison", "exemple", "--heure", "25h"]));
    let own = "${home}/.local/share/maison/maison.json";
    createFolder("${home}/.local/share/maison");
    writeFile(own, "{");
    let torn = draw(["plan", "b.png"]);
    checks.check("maison abîmée", "1 true {", "${torn.code} ${torn.out.startsWith("${own}, ")} ${readFile(own) ?? ""}");
    deleteFile(own);
    checks.check("ouvrir la maison", "code 124\n", shown(run(["timeout", "1", house], home)));
    checks.check("la maison d'exemple ne garde rien", "code 124\n false", "${shown(run(["timeout", "1", house, "exemple"], home))} ${fileExists(own)}");

    // « Mes échecs ».
    let chess = "${folder}/mes-echecs";
    checks.ended("echecs se construit", "", build(chess, "${folder}/echecs"));
    let think = (words: string[]) => run([chess] + words, home);
    let found = think(["cherche", "4kb1r/p2n1ppp/4q3/4p1B1/4P3/1Q6/PPP2PPP/2KR4 w k - 0 1", "--secondes", "1"]);
    checks.check("mat en deux", "0 true true", "${found.code} ${found.out.contains("mat en 2  Db8+ Cxb8 Td8#\n")} ${found.out.endsWith("\nDb8+\n")}");
    checks.ended("déjà mat", "Échec et mat\n", think(["cherche", "3Rkb1r/p4ppp/4q3/4p1B1/4P3/8/PPP2PPP/1nK5 b k - 0 1"]));
    checks.ended("pat", "Pat\n", think(["cherche", "7k/5Q2/6K1/8/8/8/8/8 b - - 0 1"]));
    checks.refused("pas une position", "« e4 » n'est pas une position. Celle du départ s'écrit « rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1 ».\n", think(["cherche", "e4"]));
    let match2 = think(["duel", "facile", "1", "--parties", "2"]);
    checks.check("un duel", "0 true", "${match2.code} ${match2.out.startsWith("Facile contre Débutant, en 2 parties : ")}");
    checks.refused("pas un niveau", "« 9 » n'est pas un niveau. Il y a : Débutant, Facile, Moyen, Bon, Fort, Très fort, Maître.\n", think(["duel", "1", "9"]));
    checks.refused("pas une partie", "« notes.txt » n'est ni une commande, ni un fichier .pgn. « --help » montre les commandes.\n", think(["notes.txt"]));
    checks.refused("partie absente", "Impossible de lire absente.pgn\n", think(["absente.pgn"]));
    writeFile("${home}/faute.pgn", "1. e4 e5 2. Nf6");
    let wrong = think(["faute.pgn"]);
    checks.check("partie illisible", "1 true", "${wrong.code} ${wrong.out.contains("Nf6")}");
    writeFile("${home}/bonne.pgn", "1. e4 e5 2. Nf3 *");
    checks.check("revoir une partie", "code 124\n", shown(run(["timeout", "1", chess, "bonne.pgn"], home)));
    checks.check("l'exemple ne garde rien", "code 124\n false", "${shown(run(["timeout", "1", chess, "exemple"], home))} ${fileExists("${home}/.local/share/echecs/partie.json")}");
    createFolder("${home}/.local/share/echecs");
    writeFile("${home}/.local/share/echecs/partie.json", "{");
    checks.check("partie gardée abîmée", "code 124\n", shown(run(["timeout", "1", chess], home)));

    // « Mon site ».
    let maker = "${folder}/mon-site";
    checks.ended("site se construit", "", build(maker, "${folder}/site"));
    let make = (words: string[]) => run([maker] + words, home);
    let site = "${home}/voyage";
    checks.ended("un premier site", "Un premier site est prêt dans voyage. La commande « voir » le montre dans le navigateur.\n", make(["nouveau", "voyage/"]));
    checks.refused("pas deux fois", "Impossible : voyage n'est pas vide, ou ne peut pas être créé.\n", make(["nouveau", "voyage"]));
    checks.ended("le site fini", "4 pages et 1 autre fichier dans ${site}/site\n", make(["faire", "~/voyage"]));
    checks.check("ses fichiers", "ecrire.html images/collines.svg index.html journal/${now().year}", [
        "ecrire.html", "images/collines.svg", "index.html"].filter(f => fileExists("${site}/site/${f}")).join(" ") + " "
        + ((listAllFiles("${site}/site/journal") ?? []).map(f => f.substring(site.length + 6, site.length + 18)))[0]);
    writeFile("${site}/index.md", "# Départ\n[a](rien.md)\n");
    checks.ended("un lien cassé", "index.md:2 : « rien.md » n'existe pas\n4 pages et 1 autre fichier dans ailleurs, 1 problème à corriger\n",
        make(["faire", "voyage", "ailleurs"]));
    checks.refused("pas par-dessus", "vrac contient déjà autre chose qu'un site fait par ce programme ; choisissez un autre dossier.\n", make(["faire", "voyage", "vrac"]));
    checks.refused("aucun texte", "Album ne contient aucun texte en .md ; « nouveau » crée un premier site.\n", make(["voir", "Album"]));
    checks.refused("site absent", "absent n'est pas un dossier.\n", make(["faire", "absent"]));
    checks.check("site : inconnu", "1 1 1", "${make([]).code} ${make(["voir"]).code} ${make(["voir", "a", "b"]).code}");
    let docs = make(["faire", fullPath("docs")!, "docs"]);
    checks.check("aucun lien cassé dans docs/", "0 1", "${docs.code} ${docs.out.trim().split('\n').length}${if (docs.out.contains("corriger")) "\n" + docs.out else ""}");

    // L'aperçu : la page change dès que le texte change.
    let preview = start(() => run(["sh", "-c", "timeout 20 \"$1\" voir voyage & echo $! > \"$2\"; wait", "sh", maker, "${folder}/numero.txt"], home));
    var address = "";
    for (let i in 1..100) { address = (readFile("${folder}/adresse.txt") ?? "").trim(); if (address != "") { break; } sleep(0.05); }
    try {
        let first = httpGet(address).body;
        let news = httpGet("${address}.nouvelles").body;
        checks.check("l'aperçu", "true true true", "${first.contains("Départ</a>") || first.contains("id=\"départ\"")} ${first.contains("À corriger")} ${first.contains(news)}");
        writeFile("${site}/index.md", "# Retour\n");
        checks.check("il change", "true true", "${httpGet("${address}.nouvelles").body != news} ${httpGet(address).body.contains("id=\"retour\"")}");
        let style = httpGet("${address}style.css");
        checks.check("ses couleurs", "text/css; charset=utf-8 200 404", "${style.headers["content-type"] ?? "?"} ${httpGet("${address}images/collines.svg").status} ${httpGet("${address}rien.html").status}");
        checks.check("un dossier", "200 true", "${httpGet("${address}journal").status} ${httpGet("${address}journal").body.contains("Le premier jour")}");
    } catch (e: NetworkError) { checks.check("l'aperçu répond", "", e.message); }
    runProgram("kill", [(readFile("${folder}/numero.txt") ?? "").trim()]);
    preview.wait();

    println("applications : ${checks.count - checks.failed}/${checks.count} vérifications");
    return if (checks.failed > 0) 1 else 0;
}
