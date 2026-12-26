// Cherche les adresses gardées trop longtemps par le moteur. Un texte ou un tableau qui grandit change de place de temps en
// temps ; une méthode du moteur qui se sert ensuite de son ancienne adresse se trompe, mais seulement ce jour-là. Ici, tout change de place à
// chaque ajout, et la place rendue est remplie de déchets : une telle faute se voit alors au premier programme.
//
// Ce moteur-là est écrit dans une copie du projet, le compilateur est construit avec lui, et fait passer tests/run.gp.
//
// usage : gallop run tests/moving.gp COMPILATEUR, depuis le dossier du projet
import launch;

struct Change {
    file: string;
    old: string;
    new: string;
}

method(Change[]) changes() {
    let old = "if (Engine.textRoom - Engine.textTop < count) {";
    let wanted = "let wanted = max(2 * Engine.textRoom, max(Engine.textTop + count, 4096));";
    return [
        // Le texte en construction
        Change { file: "building.gp", old: old, new: old.replace(") {", " || Engine.textTop < 3000) {") },
        Change { file: "building.gp", old: wanted, new: "let wanted = if (Engine.textTop < 3000) Engine.textTop + count + 1 else 2 * Engine.textRoom + count;" },
        // Un tableau n'a jamais de place d'avance.
        Change { file: "lists.gp", old: "max(2 * place, 4)", new: "if (place < 200) 1 else 2 * place" },
        // Ce qui s'agrandit déménage, même quand la place suffirait, et l'ancienne place est salie.
        Change { file: "memory.gp", old: "if (from == to) { return at; }", new: "if (from == to && used > 20000) { return at; }" },
        Change { file: "memory.gp", old: "    giveKind(at, from);\n", new: "    fillBytes(at, 0xDB, sizeOfKind(from));\n    giveKind(at, from);\n" },
        // Une grande place que l'on garde est salie, elle aussi : rien ne doit compter sur les zéros d'une place neuve.
        Change { file: "memory.gp", old: "    poke(at, peek(largeOf(kind)));\n", new: "    fillBytes(at, 0xDB, size);\n    poke(at, peek(largeOf(kind)));\n" },
    ];
}

method(int) main(args: string[]) {
    let gallop = fullPath(if (args.length == 1) args[0] else "");
    if (gallop == null) {
        eprintln("usage : gallop run tests/moving.gp compilateur");
        return 2;
    }
    let folder = createTempFolder()!;
    let code = check(gallop, folder);
    erase(folder);
    return code;
}

method(int) check(gallop: string, folder: string) {
    for (let part in ["compiler", "runtime", "tests"]) { runProgram("cp", ["-r", part, folder]); }
    let engine = "${folder}/runtime/engine";
    for (let c in changes()) {
        let text = readFile("${engine}/${c.file}")!;
        if (text.split(c.old).length != 2) {
            println("${c.file} ne contient plus une seule fois « ${c.old} » : tests/moving.gp est à mettre à jour");
            return 1;
        }
        writeFile("${engine}/${c.file}", text.replace(c.old, c.new));
    }
    let names = listFolder(engine)!.filter(n => n.endsWith(".gp") && n != "machine.gp");
    let all = "${folder}/engine";
    writeFile(all, (["machine.gp"] + names).map(n => readFile("${engine}/${n}")!).join(""));
    let text = Launch { command: [gallop, "run", "tools/embed.gp", all, "engineText"] }.run();
    writeFile("${folder}/compiler/engine.gp", text.out);

    // Construit deux fois : le second compilateur se sert lui-même de ce moteur.
    let first = "${folder}/first";
    let second = "${folder}/second";
    let source = "${folder}/compiler/gallop.gp";
    for (let step in [[gallop, "build", source, "-o", first], [first, "build", source, "-o", second]]) {
        let built = Launch { command: step, isMixed: true }.run();
        if (built.code != 0) { println(built.out); return 1; }
    }
    return runProgram(gallop, ["run", "${folder}/tests/run.gp", second]) ?? 1;
}
