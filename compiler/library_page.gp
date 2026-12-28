// Tient à jour docs/library.md, la page de la bibliothèque standard : ses listes viennent des descriptions que montrent aussi les
// éditeurs, dans compiler/builtins.gp et dans les fichiers de runtime/.
//
//     gallop run compiler/library_page.gp [--ecrire]
//
// La page dit elle-même ce que contient chaque liste, dans un commentaire invisible. Ce qui le suit, jusqu'à <!-- fin -->, est vérifié,
// ou refait avec --ecrire :
//
//   <!-- méthodes: println printf -->    des méthodes qui s'écrivent seules
//   <!-- texte: split trim -->           celles d'un texte ; de même pour caractère, nombre, tableau et dictionnaire
//   <!-- type: Window -->                ce que contient ce type
//
// Tout ce que Gallop fournit doit y être : une méthode ou un type oublié est une erreur. Ses chapitres sont ceux de CHAPTERS.
import builtins;
import lexer;
import lookup;
import outline;
import parser;
import source;

let PAGE = "docs/library.md";
let SOURCES = ["library", "ranges", "json", "graphics", "network", "server", "tasks", "secrets"];
let END = "<!-- fin -->";

// Une méthode, ou un champ.
struct Row { written: string; gives: string; help: string; }

// Ce qu'annonce une déclaration : « method(int) f(x: int) » s'écrit f(x: int) et donne un int.
method(Row) rowOf(usage: string, before: string, help: string) {
    if (!usage.startsWith("method")) {
        return Row { written: before + usage.replaceFirst("let ", ""), gives: "", help: help };     // un champ, comme on le déclare
    }
    var rest = usage.substring("method".length);
    var gives = "";
    if (rest[0] == '(') {
        let end = closing(rest, 0);
        gives = rest.substring(1, end);
        rest = rest.substring(end + 1);
    }
    return Row { written: before + rest.trim(), gives: gives, help: help };
}

// La parenthèse qui ferme celle-ci.
method(int) closing(text: string, open: int) {
    var depth = 0;
    for (let i in open..<text.length) {
        if (text[i] == '(') { depth++; }
        if (text[i] == ')') { depth--; }
        if (depth == 0) { return i; }
    }
    return text.length;
}

class Library {
    let texts: string[Item] = [];       // chaque déclaration de runtime/, et le fichier où elle est
    let types: Item[string] = [];
    let methods: Item[][string] = [];
    let problems: string[] = [];
    let shown: string[] = [];           // ce que la page montre

    constructor() {
        for (let name in SOURCES) {
            let source = Source { path: "runtime/${name}.gp", text: readFile("runtime/${name}.gp")! };
            let tokens = Lexer(source).run();
            for (let item in outlineOf(source.text, tokens, Parser { source: source, tokens: tokens, isLibrary: true }.run())) {
                if (item.isPrivate || item.name.startsWith("gp_") || item.entry == Entry.Constant) { continue; }
                texts[item] = source.text;
                if (item.entry == Entry.Function) { methods[item.name] = methods.get(item.name, []) + [item]; } else { types[item.name] = item; }
            }
        }
    }

    // --- Ce qui est déclaré dans runtime/ ---

    // « method(int) f(x: int) » ou « let nom: string », sans le corps ni la valeur de départ.
    method(string) declaration(text: string, item: Item, owner: string) {
        let line = text.substring(item.span.start, item.span.end()).split('\n')[0];
        if (item.entry == Entry.Field) { return "let ${item.name}: ${item.detail}"; }
        let start = item.nameSpan.start - item.span.start;
        let open = line.substring(start).indexOf("(")! + start;
        let end = closing(line, open) + 1;
        return if (item.entry == Entry.Constructor) "method(${owner}) ${owner}${line.substring(open, end)}" else line.substring(0, end);
    }

    // Ce dont un programme ne se sert pas.
    method(bool) isInside(text: string, item: Item) {
        if (item.isPrivate || item.name.startsWith("gp_") || item.name == "destructor" || text.substring(item.span.start).startsWith("protected ")) { return true; }
        let declared = declaration(text, item, "");
        return declared.contains(": Gp") || declared.contains(": Link");
    }

    method(string) helpOf(text: string, item: Item, owner: string) {
        let help = commentOf(text, item.span.start).replace("\n", " ");
        if (help == "") { problems.push("${owner}${item.name} n'a pas de description"); }
        return help;
    }

    method(string[]) typeList(name: string) {
        let type = types[name] ?? { problems.push("« ${name} » n'est pas un type de runtime/"); return []; };
        let text = texts[type]!;
        let lines = [escaped(sentence(helpOf(text, type, "")))];
        let cases = type.children.filter(c => c.entry == Entry.Case).map(c => "`${c.name}${c.detail}`");
        if (cases.length > 0) { lines.pushAll(["", "Ses cas : ${cases.join(", ")}."]); }
        let rows: Row[] = [];
        let members = type.children.filter(c => c.entry != Entry.Case && !isInside(text, c));
        for (let isMaking in [true, false]) {       // comment le créer, d'abord
            for (let c in members) {
                if ((c.entry == Entry.Constructor) == isMaking) { rows.push(rowOf(declaration(text, c, name), "", helpOf(text, c, "${name}."))); }
            }
        }
        if (rows.length > 0) { lines.pushAll([""] + list(rows)); }
        return lines;
    }

    // --- Les listes ---

    method(string[]) methodList(home: Home, before: string, names: string[]) {
        let rows: Row[] = [];
        for (let name in names) {
            let known = builtins().find(b => b.home == home && b.name == name) ?? { problems.push("« ${name} » n'existe pas"); continue; };
            let declared = if (home == Home.Global) methods.get(name, []) else [];
            for (let item in declared) { let text = texts[item]!; rows.push(rowOf(declaration(text, item, ""), "", helpOf(text, item, ""))); }
            if (declared.length == 0) { rows.push(rowOf(known.usage, before, known.help)); }
        }
        return list(rows);
    }

    method(string[]) list(rows: Row[]) {
        return rows.map(r => ["- `${r.written}`${if (r.gives == "") "" else " → `${r.gives}`"}  ", "  ${escaped(sentence(r.help))}"]).flatten();
    }

    // La page, avec ses listes refaites.
    method(string) filled(page: string) {
        let lines: string[] = [];
        var isOld = false;      // dans une liste à remplacer
        for (let line in page.split('\n')) {
            if (isOld && line != END) { continue; }
            isOld = false;
            lines.push(line);
            if (!line.startsWith("<!-- ") || line == END || !line.contains(": ")) { continue; }
            let words = line.substring(5, line.length - 4).split(": ");
            let names = words[1].split(' ');
            let made = match (words[0]) {
                "méthodes" => methodList(Home.Global, "", names);
                "texte" => methodList(Home.Text, "texte.", names);
                "caractère" => methodList(Home.Letter, "c.", names);
                "nombre" => methodList(Home.Number, "n.", names);
                "tableau" => methodList(Home.List, "t.", names);
                "dictionnaire" => methodList(Home.Map, "d.", names);
                "type" => typeList(names[0]);
                else => null;
            };
            if (made == null) { continue; }     // une consigne pour tests/guide.gp
            for (let n in names) { shown.push("${words[0]}: ${n}"); }
            lines.pushAll(made);
            isOld = true;
        }
        if (isOld) { problems.push("une liste n'est jamais refermée par ${END}"); }
        return lines.join("\n");
    }

    method checkChapters(page: string) {
        let titles = page.split('\n').filter(l => l.startsWith("## ")).map(l => l.substring(3)).filter(t => !t.contains(" "));
        if (titles != CHAPTERS.copy()) { problems.push("ses chapitres sont ${titles}, et non ${CHAPTERS.copy()}"); }
    }

    method findForgotten() {
        for (let b in builtins()) {
            let word = match (b.home) {
                Global => "méthodes"; Text => "texte"; Letter => "caractère"; Number => "nombre"; List => "tableau"; Map => "dictionnaire";
            };
            if (!shown.contains("${word}: ${b.name}")) { problems.push("il manque « ${word}: ${b.name} »"); }
        }
        types.remove("char..");         // la même que « int.. », pour des caractères : la page le dit
        for (let name in types.keys()) { if (!shown.contains("type: ${name}")) { problems.push("il manque « type: ${name} »"); } }
        for (let name in methods.keys()) { if (!shown.contains("méthodes: ${name}")) { problems.push("il manque « méthodes: ${name} »"); } }
        for (let i, s in shown) { if (shown.indexOf(s)! != i) { problems.push("« ${s} » y est deux fois"); } }
    }
}

// Avec une majuscule et un point, pour les commentaires qui n'en ont pas.
method(string) sentence(text: string) {
    if (text == "") { return ""; }
    let first = text.substring(0, 1);
    let isWord = text.length > 1 && text[1] != '(' && !text.startsWith("http");
    return (if (isWord) first.toUpper() else first) + text.substring(1) + (if (['.', ':', ';', '?', '!'].contains(text[text.length - 1])) "" else ".");
}

// Ce qui voudrait dire autre chose dans un texte .md.
method(string) escaped(text: string) { return text.replace("<", "&lt;").replace("*", "\\*"); }

method(int) main(args: string[]) {
    let library = Library();
    let page = readFile(PAGE) ?? "";
    let made = library.filled(page);
    library.checkChapters(page);
    library.findForgotten();
    if (args.contains("--ecrire")) { writeFile(PAGE, made); }
    else if (made != page) { library.problems.push("les listes de ${PAGE} ne sont plus à jour ; « gallop run compiler/library_page.gp --ecrire » les refait"); }
    for (let p in library.problems) { println("ÉCHEC ${p}"); }
    println("bibliothèque : ${library.shown.length} noms, ${library.problems.length} défaut${if (library.problems.length > 1) "s" else ""}");
    return if (library.problems.length > 0) 1 else 0;
}
