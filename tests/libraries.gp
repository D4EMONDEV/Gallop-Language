// Les paquets du registre marchent-ils avec ce Gallop ? Ajoute la dernière version de chacun à un projet vide, comme le ferait n'importe qui, et lance ses tests.
//
// usage : gallop run tests/libraries.gp ./gallop [nom...]
import launch;

// Ce que montre « gallop search » : un paquet par ligne, puis une ligne vide et un conseil.
method(string[]) namesIn(text: string) {
    let names: string[] = [];
    for (let line in text.split('\n')) {
        if (line == "") { break; }
        names.push(line.split(' ')[0]);
    }
    return names;
}

// Ce qui ne va pas ; null si tout va bien.
method(string?) problemOf(name: string, gallop: string) {
    let folder = createTempFolder()!;
    let created = Launch { command: [gallop, "new", "essai"], folder: folder, isMixed: true }.run();
    if (created.code != 0) { return created.out; }
    let added = Launch { command: [gallop, "add", name], folder: "${folder}/essai", isMixed: true, seconds: 100 }.run();
    if (added.code != 0) { return added.out; }
    if (added.out.contains("sécurisé")) { return "gallop prévient à tort, ou GALLOP_REGISTRY choisit un autre registre :\n${added.out}"; }
    let place = "${folder}/essai/packages/${name.replace("-", "_")}";
    // La commande gallop a sa copie de zip, pour se construire sans aucun paquet : une correction doit aller aux deux endroits.
    if (name == "zip") {
        for (let file in ["zip.gp", "deflate.gp"]) {
            if (readFile("${place}/${file}") != readFile("compiler/${file}")) { return "compiler/${file} n'est plus celui du paquet"; }
        }
    }
    // Ni fenêtre ni son : celui qui a des boutons les essaie sans écran.
    let settings = ["NO_COLOR=1", "SDL_VIDEO_DRIVER=dummy", "SDL_AUDIO_DRIVER=dummy"];
    let tested = Launch { command: [gallop, "test", "--leak-check"], folder: place, settings: settings, isMixed: true, seconds: 100 }.run();
    if (tested.code != 0) { return tested.out; }
    println("${name.alignLeft(10)} ${tested.out.trim().split('\n').last()}");
    return null;
}

method(int) main(args: string[]) {
    if (args.length == 0) {
        eprintln("usage : gallop run tests/libraries.gp gallop [nom...]");
        return 2;
    }
    let gallop = fullPath(args[0]) ?? args[0];
    let search = Launch { command: [gallop, "search"] }.run();
    if (search.code != 0) { println(search.err); return 1; }
    let names = namesIn(search.out).filter(n => args.length == 1 || args.contains(n));
    var failed = 0;
    for (let i, problem in together(names, 4, n => problemOf(n, gallop))) {
        if (problem == null) { continue; }
        failed++;
        println("ÉCHEC ${names[i]}\n    ${indented(problem)}");
    }
    println("paquets du registre : ${names.length - failed}/${names.length}");
    return if (failed > 0 || names.length == 0) 1 else 0;
}

test "lit ce que montre gallop search" {
    check(namesIn("un    Le premier\ndeux  Le second\n\npour en ajouter un : gallop add un\n") == ["un", "deux"]);
    check(namesIn("") == []);
}
