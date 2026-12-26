// Ce que contient un dossier, compté par sorte de fichier :  gallop run examples/inventaire.gp examples

// Le contenu du dossier. S'il est illisible, le programme s'arrête : inutile de renvoyer null jusqu'à main.
method(string[]) contentOf(folder: string) {
    let names = listFolder(folder);
    if (names == null) {
        eprintln("« ${folder} » n'est pas un dossier lisible.");
        exit(2);
    }
    return names;
}

// « PHOTO.JPG » et « chat.jpg » sont de la même sorte ; « .bashrc » n'en a pas.
method(string) kindOf(name: string) {
    let parts = name.split('.');
    let last = parts.last();
    return if (parts.length < 2 || last == "" || parts[0] == "" && parts.length == 2) "autres" else last.toLower();
}

method main(args: string[]) {
    let folder = if (args.length > 0) args[0] else ".";
    let counts: int[string] = [];
    for (let name in contentOf(folder)) {
        let kind = if (folderExists("${folder}/${name}")) "dossiers" else kindOf(name);
        counts[kind] = (counts[kind] ?? 0) + 1;
    }
    let kinds = counts.keys();
    kinds.sortBy(k => -counts[k]!);
    println("CONTENU DE ${folder.toUpper()}");
    for (let kind in kinds) { println("${kind.alignLeft(12, '.')}${counts[kind]!.alignRight(5, '.')}"); }
}
