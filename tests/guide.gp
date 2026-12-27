// Vérifie que docs/guide.md dit vrai : chaque exemple est lancé, et doit afficher ce que montre le guide.
//
//   ```gallop      un programme, ou seulement l'intérieur de main() ; il doit être accepté et s'exécuter sans fuite de mémoire
//   ```text        juste après lui, exactement ce qu'il affiche
//   ```console     des commandes « $ gallop ... », chacune suivie de ce qu'elle affiche, lancées dans le dossier du chapitre
//
// Un commentaire invisible, juste avant l'exemple, précise au besoin :
//
//   <!-- fichier: x.gp -->    ce bloc est le contenu de ce fichier, que les commandes du chapitre utilisent
//   <!-- saisie: a|b -->     ce que l'on tape, ligne par ligne ; le guide le montre, comme un terminal, alors que le programme ne l'affiche pas
//   <!-- refusé -->          le compilateur doit le refuser, avec les messages du bloc ```text
//   <!-- à lire -->          il est seulement vérifié : une fenêtre, un tirage au hasard ou le réseau n'affiche jamais la même chose
//
// Il vérifie aussi que chaque lien du guide, du README, de l'accueil du site et des décisions mène quelque part. Il sert de même pour docs/library.md.
//
// usage : gallop run tests/guide.gp COMPILATEUR [--ecrire] [GUIDE]
//
// --ecrire remplace dans le guide ce qu'affichent les exemples, à relire ensuite.
import launch;

struct Block {
    kind: string;
    note: string;
    body: string;
    start: int;         // le rang de sa première ligne, commentaire compris
    end: int;           // et de celle qui le ferme

    // Ce que l'on tape au clavier.
    method(string[]) typed() { return if (note.startsWith("saisie: ")) note.replaceFirst("saisie: ", "").split('|') else []; }
    method(string?) file() { return if (note.startsWith("fichier: ")) note.replaceFirst("fichier: ", "") else null; }
    method(bool) isKnown() {
        return ["gallop", "text", "console", "bash", "json", "toml"].contains(kind)
            && (["", "refusé", "à lire"].contains(note) || note.startsWith("saisie: ") || file() != null && !note.replaceFirst(": ", "").contains(" "));
    }
}

// Ce que l'on a trouvé dans un chapitre.
struct Chapter {
    text: string;       // corrigé
    problems: string[];
    count: int;         // ses exemples
}

// Des lignes du chapitre à remplacer.
struct Change {
    block: Block;
    text: string;
}

method(Block[]) blocksIn(lines: string[]) {
    let blocks: Block[] = [];
    var i = 0;
    while (i < lines.length) {
        let kind = lines[i].replaceFirst("```", "");
        let end = if (lines[i].startsWith("```") && kind != "") endOf(lines, i) else null;
        if (end == null) { i++; continue; }
        let before = if (i > 0) lines[i - 1] else "";
        let hasNote = before.startsWith("<!-- ") && before.endsWith(" -->");
        blocks.push(Block {
            kind: kind, note: if (hasNote) before.substring(5, before.length - 4) else "",
            body: lines.slice(i + 1, end).map(l => l + "\n").join(""), start: if (hasNote) i - 1 else i, end: end
        });
        i = end + 1;
    }
    return blocks;
}

// La ligne qui ferme le bloc ouvert ici.
method(int?) endOf(lines: string[], open: int) {
    for (let i in open + 1..<lines.length) { if (lines[i] == "```") { return i; } }
    return null;
}

struct Guide {
    gallop: string;

    method(Outcome) run(folder: string, command: string[], typed: string?) {
        // Un test qui échoue ne range rien ; ailleurs, --leak-check s'en charge.
        let settings = ["NO_COLOR=1", "XDG_DATA_HOME=${folder}", "ASAN_OPTIONS=detect_leaks=0"];
        return Launch { command: command, folder: folder, settings: settings, typed: typed, isMixed: true, seconds: 120 }.run();
    }

    // Un chapitre : ses exemples dans l'ordre, car ils partagent un dossier.
    method(Chapter) check(text: string) {
        let folder = createTempFolder()!;
        let lines = text.split('\n');
        let blocks = blocksIn(lines);
        let problems: string[] = [];
        let changes: Change[] = [];
        var count = 0;
        for (let i, b in blocks) {
            let problem = (what: string) => { problems.push("${lines[0]}, « ${b.body.trim().split('\n')[0]} » : ${what}"); };
            if (b.kind == "gallop" || b.kind == "console") { count++; }
            if (!b.isKnown()) { problem("bloc inconnu"); continue; }
            if (let file = b.file()) {
                let path = "${folder}/${file}";
                createFolder(path.substring(0, path.length - file.split('/').pop().length) + ".");
                writeFile(path, b.body);
                continue;
            }
            if (b.kind == "console") {
                let now = console(folder, b.body);
                if (now == b.body) { continue; }
                problem("on lit maintenant\n${now}");
                changes.push(Change { block: b, text: now });
            }
            if (b.kind != "gallop") { continue; }

            var shown: Block? = null;
            if (i + 1 < blocks.length) {
                let next = blocks[i + 1];
                if (next.kind == "text" && lines.slice(b.end + 1, next.start).join("").trim() == "") { shown = next; }
            }
            let name = "exemple${i}.gp";
            let isWhole = b.body.split('\n').any(l => l.startsWith("method main(") || l.startsWith("method(int) main(") || l.startsWith("test \""));
            writeFile("${folder}/${name}", if (isWhole) b.body else "method main() {\n${b.body}}\n");
            var output = "";
            if (b.note == "à lire") {
                output = run(folder, [gallop, "check", name], null).out;
                if (output != "") { problem(output); }
                continue;
            } else if (b.note == "refusé") {
                let r = run(folder, [gallop, "check", name], null);
                if (r.code == 0) { problem("il devrait être refusé"); }
                output = r.out.split('\n').filter(l => l.startsWith("erreur")).map(l => l + "\n").join("");
            } else {
                writeFile("${folder}/saisie", b.typed().map(l => l + "\n").join(""));
                let r = run(folder, [gallop, "run", "--debug", "--leak-check", name], "${folder}/saisie");
                output = r.out;
                if (r.code != 0) { problem("code ${r.code}\n${output}"); }
                else if (shown == null && output != "") { problem("ce qu'il affiche manque dans le guide"); }
            }
            if (shown == null) { continue; }
            var expected = shown.body;
            for (let line in b.typed()) { expected = expected.replaceFirst(line + "\n", ""); }
            if (output == expected) { continue; }
            problem("il affiche maintenant\n${output}");
            if (b.typed().length == 0) { changes.push(Change { block: shown, text: output }); }
        }
        deleteWholeFolder(folder);

        var result = "";
        var next = 0;
        for (let c in changes) {
            let opening = if (c.block.note == "") c.block.start else c.block.start + 1;
            result += lines.slice(next, opening + 1).map(l => l + "\n").join("") + c.text;
            next = c.block.end;
        }
        return Chapter { text: result + lines.slice(next, lines.length).join("\n"), problems: problems, count: count };
    }

    // Le même texte, avec ce qu'affichent vraiment ses commandes.
    method(string) console(folder: string, body: string) {
        var now = "";
        for (let line in body.split('\n')) {
            if (!line.startsWith("$ ")) { continue; }
            let command = line.substring(2, line.length);
            if (!command.startsWith("gallop ")) { return body + "« ${command} » n'est pas une commande gallop"; }
            now += "${line}\n" + run(folder, ["sh", "-c", "gallop() { \"$0\" \"$@\"; }\n${command}", gallop], null).out;
        }
        return now;
    }
}

// --- Les liens ---

// Ce texte sans ses blocs de code.
method(string[]) withoutCode(text: string) {
    let lines = text.split('\n');
    var next = 0;
    let kept: string[] = [];
    for (let i, line in lines) {
        if (i < next) { continue; }
        if (line.startsWith("```") && let end = endOf(lines, i)) { next = end + 1; } else { kept.push(line); }
    }
    return kept;
}

// Les adresses des titres, comme les fabrique GitHub.
method(string[]) anchorsIn(text: string) {
    let found: string[] = [];
    for (let line in withoutCode(text)) {
        if (!line.startsWith("#")) { continue; }
        var anchor = "";
        for (let c in line.substring(line.split(' ')[0].length + 1, line.length).toLower()) {
            if (c == ' ') { anchor += '-'; }
            else if (string(c).toUpper() != string(c) || c >= '0' && c <= '9' || c == '-' || c == '_') { anchor += c; }
        }
        found.push(anchor);
    }
    return found;
}

method(string[]) deadLinks(path: string) {
    let text = readFile(path)!;
    let name = path.split('/').pop();
    let folder = path.substring(0, path.length - name.length);
    let dead: string[] = [];
    for (let line in withoutCode(text)) {
        var outside = "";                       // sans ce qui est `entre ces signes`
        for (let i, part in line.split('`')) { if (i % 2 == 0) { outside += part; } }
        for (let i, part in outside.split("](")) {
            if (i == 0 || !part.contains(")")) { continue; }
            let link = part.split(')')[0];
            if (link == "" || link.contains(" ") || link.startsWith("http")) { continue; }
            let words = link.split('#');
            let target = if (words[0] == "") path else folder + words[0];
            let isThere = fileExists(target) || folderExists(target);
            if (!isThere || words.length > 1 && !anchorsIn(readFile(target) ?? "").contains(words[1])) {
                dead.push("${name} : le lien « ${link} » ne mène nulle part");
            }
        }
    }
    return dead;
}

method(int) main(args: string[]) {
    let words = args.filter(a => a != "--ecrire");
    if (words.length == 0) {
        eprintln("usage : gallop run tests/guide.gp compilateur [--ecrire] [guide]");
        return 2;
    }
    let path = if (words.length > 1) words[1] else "docs/guide.md";
    let guide = Guide { gallop: fullPath(words[0]) ?? words[0] };
    let parts = readFile(path)!.split("\n## ");
    for (let i in 1..<parts.length) { parts[i] = "## " + parts[i]; }

    let chapters = together(parts, processors(), p => guide.check(p));
    if (args.contains("--ecrire")) { writeFile(path, chapters.map(c => c.text).join("\n")); }
    let problems = chapters.map(c => c.problems).flatten() + [path, "README.md", "docs/index.md", "docs/decisions.md"].map(deadLinks).flatten();
    for (let p in problems) {
        let shown = indented(p);
        println("ÉCHEC ${if (shown.length > 1500) shown.substring(0, 1500) else shown}");
    }
    println("guide : ${chapters.map(c => c.count).sum()} exemples, ${problems.length} défaut${if (problems.length > 1) "s" else ""}");
    return if (problems.length > 0) 1 else 0;
}
