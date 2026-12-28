// Les paquets de packages.toml marchent-ils avec ce Gallop ? Prend la dernière version de chacun sur Internet, et lance ses tests.
//
// usage : gallop run tests/libraries.gp ./gallop [nom...]
import launch;

struct Library {
    name: string;
    address: string;
}

// Un paquet est annoncé par [son nom], puis git = "son adresse".
method(Library[]) librariesOf(text: string) {
    let found: Library[] = [];
    var name = "";
    for (let line in text.split('\n')) {
        if (line.startsWith("[")) { name = line.trim().replace("[", "").replace("]", ""); }
        if (line.startsWith("git = ")) { found.push(Library { name: name, address: line.split("\"")[1] }); }
    }
    return found;
}

// Ce qui ne va pas ; null si tout va bien.
method(string?) problemOf(library: Library, gallop: string) {
    let folder = createTempFolder()!;
    let copied = Launch { command: ["git", "clone", "-q", "--depth", "1", library.address, "${folder}/paquet"], isMixed: true, seconds: 100 }.run();
    if (copied.code != 0) { return copied.out; }
    // Ni fenêtre ni son : celui qui a des boutons les essaie sans écran.
    let settings = ["NO_COLOR=1", "SDL_VIDEO_DRIVER=dummy", "SDL_AUDIO_DRIVER=dummy"];
    let tested = Launch { command: [gallop, "test", "--leak-check"], folder: "${folder}/paquet", settings: settings, isMixed: true, seconds: 100 }.run();
    let lines = tested.out.trim().split('\n');
    if (tested.code == 0) { println("${library.name.alignLeft(10)} ${lines.last()}"); }
    return if (tested.code == 0) null else tested.out;
}

method(int) main(args: string[]) {
    if (args.length == 0) {
        eprintln("usage : gallop run tests/libraries.gp gallop [nom...]");
        return 2;
    }
    let gallop = fullPath(args[0]) ?? args[0];
    let libraries = librariesOf(readFile("packages.toml")!).filter(l => args.length == 1 || args.contains(l.name));
    var failed = 0;
    for (let i, problem in together(libraries, 4, l => problemOf(l, gallop))) {
        if (problem == null) { continue; }
        failed++;
        println("ÉCHEC ${libraries[i].name}\n    ${indented(problem)}");
    }
    println("paquets de la liste : ${libraries.length - failed}/${libraries.length}");
    return if (failed > 0 || libraries.length == 0) 1 else 0;
}

test "lit la liste des paquets" {
    let list = librariesOf("# rien\n[un]\ngit = \"https://a/b\"\ndescription = \"x\"\n\n[deux]\ngit = \"../c\"\n");
    check(list == [Library { name: "un", address: "https://a/b" }, Library { name: "deux", address: "../c" }]);
}
