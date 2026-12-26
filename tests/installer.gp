// Vérifie l'installateur de « make installer » : il installe Gallop dans des dossiers personnels vides, et les rend comme il les a
// trouvés.
//
// usage : gallop run tests/installer.gp dist/gallop-0.1.0-linux-x86_64.sh
import launch;

class Checks {
    var count: int = 0;
    var failed: int = 0;

    method check(name: string, isTrue: bool, details: string) {
        count++;
        if (isTrue) { return; }
        failed++;
        println("ÉCHEC ${name}\n    ${indented(details)}");
    }
}

// Un ordinateur imaginaire : son dossier personnel, et les seules commandes que l'installateur a le droit de voir.
struct Computer {
    home: string;
    path: string;
    shell: string = "/bin/bash";

    method(Outcome) run(command: string[]) {
        let words = ["env", "-i", "HOME=${home}", "PATH=${path}", "SHELL=${shell}", "LC_ALL=C.UTF-8", "NO_COLOR=1", "TMPDIR=${home}/tmp"] + command;
        return Launch { command: words, folder: home, isMixed: true, seconds: 120 }.run();
    }

    // Tout ce que contient le dossier personnel, sauf ce qui est provisoire.
    method(string) content() {
        return Launch { command: ["sh", "-c", "find . -path ./tmp -prune -o -type f -print | sort | xargs -r -d '\\n' cksum"], folder: home }.run().out;
    }

    method(string) folders() {
        return Launch { command: ["sh", "-c", "find . -path ./tmp -prune -o -type d -print | sort"], folder: home }.run().out;
    }

    method(int) leftovers() { return (listFolder("${home}/tmp") ?? []).length; }
}

let FAKE_CODE = """
    #!/bin/sh
    echo "$@" >> "$HOME/tmp/../code.txt"
    [ ! -e "$HOME/refuse" ]

    """;

method(int) main(args: string[]) {
    if (args.length != 1) {
        eprintln("usage : gallop run tests/installer.gp installateur");
        return 2;
    }
    let installer = fullPath(args[0]) ?? args[0];
    let root = createTempFolder()!;
    let checks = Checks { };
    let computer = (name: string, path: string) => {
        createFolder("${root}/${name}/tmp");
        return Computer { home: "${root}/${name}", path: path };
    };
    let usual = "/usr/bin:/bin";

    // Un premier ordinateur, avec un espace et un accent dans son nom. VS Code y est.
    let first = computer("Zoé et Max", "${root}/faux:${usual}");
    createFolder("${root}/faux");
    writeFile("${root}/faux/code", FAKE_CODE);
    makeExecutable("${root}/faux/code");
    writeFile("${first.home}/.bashrc", "alias ll='ls -l'");         // sans fin de ligne
    let before = first.content();
    let folders = first.folders();

    var r = first.run(["sh", installer, "--help"]);
    checks.check("--help", r.code == 0 && r.out.contains("--uninstall"), r.out);
    checks.check("--help n'installe rien", first.content() == before, first.content());
    r = first.run(["sh", installer, "--truc"]);
    checks.check("option inconnue", r.code == 1 && r.out.contains("« --truc »"), r.out);
    r = first.run(["sh", installer, "--uninstall"]);
    checks.check("rien à retirer", r.code == 1 && r.out.contains("n'a pas été installé"), r.out);

    r = first.run(["sh", installer, "--yes"]);
    let local = "${first.home}/.local";
    let share = "${local}/share/gallop";
    checks.check("installe", r.code == 0 && r.out.contains("✓ un premier programme"), r.out);
    checks.check("dit où", r.out.contains(" dans ~/.local\n") && r.out.contains(" ~/.local/share/gallop/uninstall"), r.out);
    checks.check("rien de provisoire", first.leftovers() == 0, "${listFolder("${first.home}/tmp") ?? []}");
    let version = first.run(["${local}/bin/gallop", "--version"]).out;
    checks.check("la bonne version", version.startsWith("Gallop ") && r.out.contains(version.trim()), version);
    checks.check("les documents", fileExists("${share}/LICENSE") && fileExists("${share}/docs/guide.md") && fileExists("${share}/examples/tour.gp")
        && fileExists("${share}/applications/budget/main.gp"), first.content());
    checks.check("l'extension", (readFile("${first.home}/code.txt") ?? "") == "--install-extension ${share}/gallop.vsix --force\n",
        readFile("${first.home}/code.txt") ?? "rien");
    checks.check("PATH", (readFile("${first.home}/.bashrc") ?? "")
        == "alias ll='ls -l'\nexport PATH=\"$HOME/.local/bin:$PATH\" # ajouté par Gallop\n", readFile("${first.home}/.bashrc") ?? "");
    r = first.run(["bash", "-c", ". ~/.bashrc; gallop new jeu && cd jeu && gallop run"]);
    checks.check("un premier projet", r.code == 0, r.out);
    runProgram("rm", ["-r", "${first.home}/jeu"]);
    r = first.run(["${local}/bin/gallop", "run", "${share}/examples/tour.gp"]);
    checks.check("un exemple", r.code == 0, r.out);

    // Une deuxième fois, après une version qui avait un fichier de plus et un autre abîmé.
    let installed = first.content();
    let notes = readFile("${share}/installed.json")!;
    createFolder("${share}/ancien");
    writeFile("${share}/ancien/a.txt", "a");
    writeFile("${share}/examples/tour.gp", "abîmé");
    writeFile("${share}/examples/à moi.gp", "à moi");
    writeFile("${share}/installed.json", notes.replaceFirst("\"files\": [", "\"files\": [\"share/gallop/ancien/a.txt\", "));
    r = first.run(["sh", installer, "--yes"]);
    checks.check("remplace", r.code == 0, r.out);
    checks.check("ce qui n'est pas à lui reste", fileExists("${share}/examples/à moi.gp"), "");
    checks.check("l'ancien fichier part", !folderExists("${share}/ancien"), "");
    runProgram("rm", ["${share}/examples/à moi.gp"]);
    writeFile("${first.home}/code.txt", "--install-extension ${share}/gallop.vsix --force\n");
    checks.check("le même résultat", first.content() == installed, "${installed}---\n${first.content()}");

    // Puis il s'en va.
    deleteFile("${first.home}/code.txt");
    r = first.run(["${share}/uninstall"]);
    checks.check("retire", r.code == 0 && r.out.contains("est retiré"), r.out);
    checks.check("l'extension part", (readFile("${first.home}/code.txt") ?? "") == "--uninstall-extension gallop.gallop\n", readFile("${first.home}/code.txt") ?? "rien");
    deleteFile("${first.home}/code.txt");
    checks.check("la ligne part", (readFile("${first.home}/.bashrc") ?? "") == "alias ll='ls -l'\n", readFile("${first.home}/.bashrc") ?? "");
    writeFile("${first.home}/.bashrc", "alias ll='ls -l'");
    checks.check("le dossier est comme avant", first.content() == before, first.content());
    checks.check("sans dossier de plus", first.folders() == folders, first.folders());
    checks.check("plus de dossier", !folderExists(share), "");
    checks.check("rien de provisoire non plus", first.leftovers() == 0, "");

    // Un autre : personne au clavier, pas de VS Code, un autre shell, un dossier choisi.
    let second = computer("deux", usual) with { shell: "/usr/bin/fish" };
    r = second.run(["sh", installer, "--no-vscode", "--prefix", "mes outils"]);
    checks.check("dossier choisi", r.code == 0 && fileExists("${second.home}/mes outils/bin/gallop"), r.out);
    checks.check("dit quoi ajouter au PATH", r.out.contains("export PATH=\"$HOME/mes outils/bin:$PATH\""), r.out);
    checks.check("ne change aucun réglage", (listFolder(second.home) ?? []) == ["mes outils", "tmp"], "${listFolder(second.home) ?? []}");
    r = second.run(["${second.home}/mes outils/share/gallop/uninstall"]);
    checks.check("retire de là aussi", r.code == 0 && !folderExists("${second.home}/mes outils/share/gallop"), r.out);

    // VS Code refuse, et gallop est déjà connu du terminal.
    let third = computer("trois", "${root}/trois/.local/bin:${root}/faux:${usual}");
    writeFile("${third.home}/refuse", "");
    r = third.run(["sh", installer]);
    checks.check("VS Code refuse", r.code == 0 && r.out.contains("! VS Code a refusé"), r.out);
    checks.check("PATH déjà bon", !r.out.contains("PATH"), r.out);

    // Personne pour répondre à la question.
    let silent = computer("silence", usual);
    writeFile("${silent.home}/.bashrc", "#\n");
    r = silent.run(["sh", installer, "--no-vscode"]);
    checks.check("sans réponse, il ne change rien", r.code == 0 && (readFile("${silent.home}/.bashrc") ?? "") == "#\n" && r.out.contains("ajoutez"), r.out);

    // Rien dans son dossier : tout ce qui y arrive en repart.
    let bare = computer("vide", usual);
    r = bare.run(["sh", installer, "--yes", "--no-vscode"]);
    checks.check("crée .bashrc", r.code == 0 && fileExists("${bare.home}/.bashrc"), r.out);
    r = bare.run(["${bare.home}/.local/share/gallop/uninstall"]);
    checks.check("il ne reste aucun fichier", bare.content() == "", bare.content());
    checks.check("ni aucun dossier", bare.folders() == ".\n", bare.folders());

    // Une installation qui échoue en route peut quand même être retirée.
    createFolder("${bare.home}/.local/share/gallop/examples/tour.gp");
    r = bare.run(["sh", installer, "--yes", "--no-vscode"]);
    checks.check("échoue en route", r.code == 1 && r.out.contains("impossible d'écrire ${bare.home}/.local/share/gallop/examples/tour.gp"), r.out);
    checks.check("il reste des fichiers", bare.content() != "", "");
    deleteFolder("${bare.home}/.local/share/gallop/examples/tour.gp");
    r = bare.run(["sh", installer, "--uninstall"]);
    checks.check("et rien ensuite", r.code == 0 && bare.content() == "", r.out + bare.content());

    // Un ordinateur sans compilateur C.
    let poor = "${root}/pauvre";
    createFolder(poor);
    for (let tool in ["sh", "uname", "tail", "tar", "gzip", "mktemp", "rm", "env", "bash", "test", "timeout"]) {
        runProgram("sh", ["-c", "ln -s \"$(command -v \"$1\")\" \"$2/$1\"", "sh", tool, poor]);
    }
    let fourth = computer("quatre", poor);
    r = fourth.run(["sh", installer]);
    checks.check("sans compilateur C", r.code == 0 && r.out.contains("ne peut pas encore lancer") && r.out.contains("il manque un compilateur C"), r.out);

    // Un dossier où l'on ne peut pas écrire, un fichier abîmé, un autre processeur, une commande qui manque.
    r = second.run(["sh", installer, "--prefix", "/proc/gallop"]);
    checks.check("dossier interdit", r.code == 1 && r.out.contains("impossible d'écrire /proc/gallop/"), r.out);
    let size = Launch { command: ["sh", "-c", "wc -c < \"$1\"", "sh", installer] }.run().out.trim().toInt()!;
    let spoil = (name: string, command: string) => {
        runProgram("sh", ["-c", command, "sh", installer, "${root}/${name}", "${size / 2}"]);
        return second.run(["sh", "${root}/${name}"]);
    };
    r = spoil("coupé.sh", "head -c \"$3\" \"$1\" > \"$2\"");
    checks.check("fichier incomplet", r.code == 1 && r.out.contains("abîmé ou incomplet"), r.out);
    r = spoil("abîmé.sh", "{ head -c \"$3\" \"$1\"; printf x; tail -c +$(($3 + 2)) \"$1\"; } > \"$2\"");
    checks.check("fichier abîmé", r.code == 1 && r.out.contains("abîmé ou incomplet"), r.out);
    createFolder("${root}/arm");
    writeFile("${root}/arm/uname", "#!/bin/sh\n[ \"$1\" = -s ] && echo Linux || echo aarch64\n");
    makeExecutable("${root}/arm/uname");
    r = (second with { path: "${root}/arm:${usual}" }).run(["sh", installer]);
    checks.check("autre processeur", r.code == 1 && r.out.contains("« aarch64 »"), r.out);
    deleteFile("${poor}/gzip");
    r = fourth.run(["sh", installer]);
    checks.check("sans gzip", r.code == 1 && r.out.contains("il manque la commande « gzip »"), r.out);
    checks.check("rien n'a changé", (listFolder(second.home) ?? []).length <= 2, "${listFolder(second.home) ?? []}");

    erase(root);
    println("installateur : ${checks.count - checks.failed}/${checks.count} vérifications");
    return if (checks.failed > 0) 1 else 0;
}
