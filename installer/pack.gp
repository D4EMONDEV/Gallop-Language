// Fabrique l'installateur, un seul fichier : installer/start.sh, puis une archive de tout ce qu'il installe.
//
//   gallop run installer/pack.gp dossier sortie processeur
//
// Le dossier contient « gallop » et « setup » déjà construits pour ce processeur, x86_64 ou arm64, « gallop.vsix », et « version », ce que répond
// « gallop --version » ; « make installer » et « make arm64-installer » s'en occupent.

// Exécute une commande du terminal ; arrête tout si elle échoue.
method shell(command: string, args: string[]) {
    if ((runProgram("sh", ["-ec", command, "sh"] + args) ?? 1) != 0) {
        eprintln("pack.gp : échec de « ${command} »");
        exit(1);
    }
}

method(string) read(path: string) {
    let text = readFile(path);
    if (text == null) {
        eprintln("pack.gp : impossible de lire ${path}");
        exit(1);
    }
    return text;
}

let UNINSTALL = """
    #!/bin/sh
    # Retire Gallop et tout ce que son installateur a ajouté.
    here=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd) || exit 1
    exec "$here/setup" --uninstall --prefix "\${here%/share/gallop}"

    """;

method(int) main(args: string[]) {
    if (args.length != 3 || !(args[2] is "x86_64" or "arm64")) {
        eprintln("usage : gallop run installer/pack.gp dossier sortie x86_64|arm64");
        return 2;
    }
    let build = args[0];
    let output = args[1];
    let machine = args[2];
    let name = read("${build}/version").trim();                         // Gallop 0.3.0
    let file = "${name.toLower().replace(" ", "-")}-linux-${machine}.sh";   // gallop-0.3.0-linux-x86_64.sh

    // Ce qui ira dans le dossier choisi, à la même place.
    let inside = "${build}/inside";
    let share = "${inside}/files/share/gallop";
    shell("rm -rf \"$1\"; mkdir -p \"$1/files/bin\" \"$2/docs\"", [inside, share]);
    shell("cp \"$1/version\" \"$1/setup\" \"$2\"; cp \"$1/gallop\" \"$2/files/bin\"; cp \"$1/setup\" \"$1/gallop.vsix\" \"$3\"", [build, inside, share]);
    // Le registre reste dans le dépôt : il se construit avec les fichiers de compiler/, qui ne sont pas ici.
    shell("tar -c --exclude=applications/registre LICENSE examples applications | tar -x -C \"$1\"; cp docs/*.md docs/*.png docs/*.jpg docs/site.txt \"$1/docs\"", [share]);
    writeFile("${share}/uninstall", UNINSTALL);
    shell("find \"$1\" -type d -exec chmod 755 {} +; find \"$1\" -type f -exec chmod 644 {} +", [inside]);
    shell("chmod 755 \"$1/setup\" \"$1/files/bin/gallop\" \"$2/setup\" \"$2/uninstall\"", [inside, share]);

    // Les mêmes fichiers donnent toujours le même installateur, au bit près.
    let archive = "${build}/archive.gz";
    shell("tar --sort=name --mtime=@0 --owner=0 --group=0 --numeric-owner -C \"$1\" -cf - . | gzip -9n > \"$2\"", [inside, archive]);
    let start = read("installer/start.sh");
    writeFile("${build}/start.sh", start.replace("@NAME@", name).replace("@FILE@", file)
        .replace("@ACCEPTED@", if (machine == "arm64") "aarch64 | arm64" else "x86_64 | amd64").replace("@WANTED@", if (machine == "arm64") "ARM64" else "x86-64")
        .replace("@LINE@", "${start.split('\n').length}"));
    createFolder(output);
    shell("cat \"$1/start.sh\" \"$2\" > \"$3\"; chmod 755 \"$3\"", [build, archive, "${output}/${file}"]);
    shell("printf '%s : %s octets\\n' \"$1\" \"$(wc -c < \"$1\")\"", ["${output}/${file}"]);
    return 0;
}
