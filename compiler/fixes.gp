// Les corrections qu'un éditeur propose pour une erreur : l'import qui manque, un nom à préciser, les cas d'un « match », les
// méthodes que demande une interface ou une classe « abstract ». Et pour un conseil de advice.gp : un import à retirer, un « let » à écrire.
import analysis;
import ast;
import checker;
import declarations;
import imports;
import modules;
import names;
import outline;
import source;
import token;
import type;
import uses;
import workspace;

struct Correction {
    title: string;
    problem: Message;       // l'erreur ou le conseil qui disparaît
    edits: Edit[];          // dans ce fichier
}

// Celles des messages qui touchent cette portion du fichier.
method(Correction[]) corrections(w: Workspace, a: Analysis, area: Span) {
    let fixer = Fixer { workspace: w, analysis: a };
    for (let m in a.messages) {
        let isNear = m.span.start <= area.end() && area.start <= m.span.end();
        if (m.path != a.path || !isNear) { continue; }
        if (m.severity == Severity.Error) { fixer.fix(m); } else if (m.severity != Severity.Note) { fixer.tidy(m); }
    }
    return fixer.found;
}

private class Fixer {
    let workspace: Workspace;
    let analysis: Analysis;
    let found: Correction[] = [];

    method(Token[]) tokens() { return analysis.tokens; }
    method(Kind) kindAt(i: int) { return if (i >= 0 && i < analysis.tokens.length) analysis.tokens[i].kind else Kind.End; }

    method add(m: Message, title: string, edits: Edit[]) {
        if (!found.any(c => c.title == title && c.problem.span == m.span)) {
            found.push(Correction { title: title, problem: m, edits: edits });
        }
    }

    method fix(m: Message) {
        let i = analysis.names().rankAt(m.span.start);
        if (i != null) {
            addImports(m, i);
            addChoices(m, i);
            addCases(m, i);
        }
        addMethods(m);
    }

    // Retire l'import inutile, ou écrit « let » pour ce qui ne change jamais. Une variable que rien ne lit reste là : sa valeur fait peut-être
    // autre chose, comme lire un fichier.
    method tidy(m: Message) {
        let i = analysis.names().rankAt(m.span.start) ?? return;
        if (i == 0) { return; }
        let before = tokens()[i - 1];
        if (before.kind == Kind.Var && m.severity == Severity.Advice) { add(m, "Écrire « let »", [write(before.span(), "let")]); }
        if (before.kind != Kind.Import || m.severity != Severity.Unused) { return; }
        var last = i;
        while (!(kindAt(last) is Semicolon or End)) { last++; }
        let start = before.start;
        var end = tokens()[last].span().end();
        let line = endOfLine(analysis.text, end);
        if (analysis.text.substring(end, line).trim() == "" && startsLine(start)) { end = min(line + (if (analysis.text.substring(line).startsWith("\r\n")) 2 else 1), analysis.text.length); }
        add(m, "Retirer cet import", [write(Span { start: start, length: end - start }, "")]);
    }

    private method(bool) startsLine(at: int) { return at == 0 || analysis.text[at - 1] == '\n'; }

    // --- Un nom que l'on ne trouve pas ---

    method addImports(m: Message, i: int) {
        let isMember = kindAt(i - 1) is Dot or QuestionDot;
        let isKnown = match (analysis.names().thingAt(i)) { null, File => false; else => true; };
        if (kindAt(i) != Kind.Name || isKnown) { return; }
        let files = importables(workspace, analysis.path, importsOf(tokens()));
        let word = tokens()[i].text;
        let named = offers(workspace, files).filter(o => o.item.name == word);
        if (isMember) {         // une méthode qu'un autre fichier ajoute à ce type
            if (named.all(o => o.item.host == "")) { return; }
            let watch = Watch { end: tokens()[i - 2].span().end() };
            analyseFile(analysis.path, analysis.text, workspace.openFiles, watch);
            let type = watch.type;
            for (let o in named) { if (type != null && o.suits(type)) { addImport(m, o.file.name); } }
            return;
        }
        for (let o in named) {
            let isCalled = o.item.entry != Entry.Constant || kindAt(i + 1) != Kind.LeftParen;
            if (isCalled && (o.item.host == "" || o.item.host == hostAt(tokens()[i].start))) { addImport(m, o.file.name); }
        }
        // cartes.Point : c'est peut-être un fichier que l'on oublie d'importer.
        for (var last = i; kindAt(last + 1) == Kind.Dot && kindAt(last + 2) == Kind.Name; last += 2) {
            let words = wordsAt(tokens(), last);
            let name = tokens()[last + 2].text;
            for (let f in files) {
                let items = if (isCalled(f.name, words) || isCalled(f.own, words)) workspace.file(f.path)?.outline() ?? [] else [];
                if (items.any(item => item.name == name && !item.isPrivate)) { addImport(m, if (isCalled(f.name, words)) f.name else f.own); }
            }
        }
    }

    // Le type auquel s'ajoute la méthode écrite à cet endroit : elle appelle les autres sans dire sur quelle valeur.
    private method(string?) hostAt(at: int) {
        return analysis.outline().find(o => o.host != "" && o.span.start <= at && at < o.span.end())?.host;
    }

    method addImport(m: Message, name: string) {
        add(m, "Ajouter « import ${name}; »", [importEdit(analysis.path, analysis.text, name)]);
    }

    // --- Un nom que plusieurs fichiers déclarent ---

    method addChoices(m: Message, i: int) {
        for (let d in analysis.program.doubts) {
            if (d.module != analysis.module() || d.at != m.span || kindAt(i) != Kind.Name) { continue; }
            for (let text in d.choices) { add(m, "Écrire « ${text} »", [write(tokens()[i].span(), text)]); }
        }
    }

    method(Edit) write(span: Span, text: string) { return Edit { path: analysis.path, span: span, text: text }; }

    // --- Les cas d'un « match » ---

    method addCases(m: Message, i: int) {
        let l = analysis.checker.lacking.find(l => l.module == analysis.module() && l.choice.span == m.span);
        if (l == null || kindAt(i) != Kind.Match) { return; }
        let open = closingOf(tokens(), i + 1);
        if (open == null || kindAt(open + 1) != Kind.LeftBrace) { return; }
        let writer = Writer { analysis: analysis };
        let type = l.type;
        let body = if (type != null) " ${writer.defaultOf(type) ?? ""};" else " { }";
        let lines = l.patterns.map(p => "${p} =>${body}");
        let title = if (lines.length == 1) "Ajouter le cas « ${l.patterns[0]} »" else "Ajouter les ${lines.length} cas qui manquent";
        let edit = insertion(open + 1, lines.map(line => [line]), false);
        if (edit != null) { add(m, title, writer.withImports(edit)); }
    }

    // Écrit ces lignes juste avant l'accolade qui ferme celle-ci. `isSpaced` : une ligne vide sépare chaque groupe.
    method(Edit?) insertion(open: int, groups: string[][], isSpaced: bool) {
        let close = closingOf(tokens(), open) ?? return null;
        let text = analysis.text;
        let newline = if (text.contains("\r\n")) "\r\n" else "\n";
        let before = tokens()[close - 1].span().end();
        let at = tokens()[close].start;
        let isEmpty = close == open + 1;
        let isLong = text.substring(before, at).contains("\n");
        if (!isLong && !isSpaced) {     // tout tient sur une ligne
            let end = if (before == at) " " else "";
            return write(Span { start: before, length: 0 }, " " + groups.map(g => g.join(" ")).join(" ") + end);
        }
        let first = tokens()[open + 1];
        let margin = marginOf(tokens()[open].start);
        let inner = if (isEmpty || lineOf(first.start) == lineOf(tokens()[open].start)) margin + "    " else marginOf(first.start);
        let gap = if (isSpaced) newline + newline else newline;
        let lines = groups.map(g => g.map(line => if (line == "") "" else inner + line).join(newline)).join(gap);
        let start = if (isEmpty || !isSpaced) "" else newline;
        if (!isLong) { return write(Span { start: before, length: at - before }, newline + start + lines + newline + margin); }
        return write(Span { start: lineOf(at), length: 0 }, start + lines + newline);
    }

    // Le début de la ligne qui contient cet endroit.
    method(int) lineOf(at: int) {
        var start = at;
        while (start > 0 && analysis.text[start - 1] != '\n') { start--; }
        return start;
    }

    method(string) marginOf(at: int) {
        let start = lineOf(at);
        var end = start;
        while (end < at && analysis.text[end] is ' ' or '\t') { end++; }
        return analysis.text.substring(start, end);
    }

    // --- Les méthodes qu'il manque à une classe ---

    method addMethods(m: Message) {
        for (let symbol in analysis.program.symbols) {
            let decl = symbol.decl;
            let asked = decl.interfaces.map(i => i.span);
            if (decl.parent != null) { asked.push(decl.parent!.span); }
            let isHere = symbol.module == analysis.module() && asked.contains(m.span);
            let lacks = analysis.program.lacking.filter(l => l.owner == symbol);
            let name = analysis.names().rankAt(decl.name.span.start);
            if (!isHere || lacks.length == 0 || name == null) { continue; }
            var open = name;
            while (kindAt(open) != Kind.LeftBrace && kindAt(open) != Kind.End) { open++; }
            let writer = Writer { analysis: analysis };
            let edit = insertion(open, lacks.map(l => writer.skeleton(l.wanted)), true);
            let title = if (lacks.length == 1) "Écrire la méthode « ${signature(lacks[0].wanted)} »"
                else "Écrire les ${lacks.length} méthodes qui manquent";
            if (edit != null) { add(m, title, writer.withImports(edit)); }
        }
    }
}

// Écrit des types et des valeurs comme on peut les lire dans ce fichier, qui n'importe peut-être pas tout ce qu'il faut.
class Writer {
    let analysis: Analysis;
    let imports: string[] = [];     // ceux à ajouter
    var isExact: bool = true;       // non si un nom ne peut pas s'écrire ici : un type du langage dont le programme prend le nom

    method(Edit[]) withImports(edit: Edit) {
        let edits = imports.map(name => importEdit(analysis.path, analysis.text, name));
        edits.push(edit);
        return edits;
    }

    method(string) typeText(type: Type) { return typeName(type, s => nameOf(s)); }

    method(string) nameOf(symbol: TypeSymbol) {
        if (symbol.module.isLibrary) {
            if (symbol.place != "") { isExact = false; }
            return symbol.label;
        }
        let scope = analysis.names().scope();
        let name = symbol.name();
        let known = symbol.template ?? symbol;
        var text = name;
        if (scope.types.contains(known)) {
            let isAlone = scope.types.filter(t => t.name() == name).length == 1 && scope.findConstant(name) == null;
            let full = if (isAlone) "" else scope.qualified(known.module, name);
            if (full != "") { text = full; }
        } else {
            let path = importName(scope.module, known.module);
            if (path != null && !imports.contains(path)) { imports.push(path); }
            if (path != null && scope.defines(name)) { text = "${shortName(path)}.${name}"; }
        }
        return if (symbol.args.length > 0) "${text}<${symbol.args.map(a => typeText(a)).join(", ")}>" else text;
    }

    // Une valeur simple de ce type, à remplacer ; null si l'on ne peut pas en inventer.
    method(string?) defaultOf(type: Type) { return defaultOf(type, 0); }

    private method(string?) defaultOf(type: Type, depth: int) {
        return match (type.shape) {
            Bool => "false";
            Char => "' '";
            Int => "0";
            Float, Double => "0.0";
            String => "\"\"";
            Nullable, Null => "null";
            List, Map => "[]";
            Fixed(element, size) => repeated(defaultOf(element, depth), size);
            Function(params, result) => lambda(params.length, if (typeText(result) == "void") "{ }" else defaultOf(result, depth));
            Enum => simpleCase(type.symbol!);
            Struct => object(type.symbol!, depth + 1);
            else => null;
        };
    }

    private method(string?) repeated(value: string?, size: int) { return if (value != null) "[${value}; ${size}]" else null; }

    private method(string?) lambda(count: int, value: string?) {
        if (value == null || count > 8) { return null; }
        let names: string[] = [];
        for (let c in "abcdefgh".substring(0, count)) { names.push("${c}"); }
        return if (count == 1) "a => ${value}" else "(${names.join(", ")}) => ${value}";
    }

    private method(string?) simpleCase(symbol: TypeSymbol) {
        let first = symbol.cases.find(c => c.fields.length == 0);
        return if (first != null) "${nameOf(symbol)}.${first.name.text}" else null;
    }

    private method(string?) object(symbol: TypeSymbol, depth: int) {
        if (depth > 3 || symbol.module.isLibrary) { return null; }
        let fields: string[] = [];
        for (let f in symbol.fields) {
            if (!f.needsValue()) { continue; }
            let value = defaultOf(f.type, depth);
            if (value == null || f.decl.isPrivate) { return null; }
            fields.push("${f.decl.name.text}: ${value}");
        }
        return "${nameOf(symbol)} { ${fields.join(", ")} }".replace("{  }", "{ }");
    }

    // La méthode à écrire, une ligne après l'autre. Quand aucune valeur simple ne convient, elle arrête le programme.
    method(string[]) skeleton(m: MethodSymbol) {
        let decl = m.decl;
        let words = (if (decl.isProtected) "protected " else "") + (if (decl.isAbstract) "override " else "");
        let result = typeText(m.result);
        let params: string[] = [];
        for (let i, type in m.params) { params.push("${decl.params[i].name.text}: ${typeText(type)}"); }
        let open = "${words}method${if (result != "void") "(${result})" else ""} ${decl.name.text}(${params.join(", ")}) {";
        if (result == "void") { return [open, "}"]; }
        let value = defaultOf(m.result);
        return [open, if (value != null) "    return ${value};" else "    exit(1);     // à écrire", "}"];
    }
}

// Le programme une fois toutes ses corrections appliquées, l'une après l'autre.
private method(string) corrected(text: string) {
    let w = Workspace { };
    w.openFiles["/a/plan.gp"] = "struct Point { x: int; }\nenum Sens { Haut, Bas }\nlet COTE = 3;\nmethod(int) Point.double2() { return 2 * x; }\nmethod string.crie() { }\n";
    w.openFiles["/a/formes.gp"] = "import plan;\ninterface Dessin { method(Point) centre(); }\n";
    var now = text;
    for (let turn in 1..10) {
        w.openFiles["/a/jeu.gp"] = now;
        let a = analyseFile("/a/jeu.gp", now, w.openFiles, null);
        let found = corrections(w, a, Span { start: 0, length: now.length });
        if (found.length == 0) { break; }
        now = changed(now, found[0].edits);
    }
    return now;
}

test "ajoute les imports qui manquent" {
    check(corrected("method main() { let p = Point { x: COTE }; }") == "import plan;\n\nmethod main() { let p = Point { x: COTE }; }");
    check(corrected("method main() { println(plan.COTE); }") == "import plan;\n\nmethod main() { println(plan.COTE); }");
    let other = "method main() { println(absent); COTE(); }";
    check(corrected(other) == other);
    check(corrected("method main() { \"a\".crie(); }") == "import plan;\n\nmethod main() { \"a\".crie(); }");
    let bare = "method string.fort() { crie(); }\nmethod main() { }";
    check(corrected(bare) == "import plan;\n\n" + bare);
    let wrong = "method main() { 'a'.crie(); crie(); \"a\".double2(); }";
    check(corrected(wrong) == wrong);
}

test "retire ce qui ne sert pas" {
    check(corrected("import plan;\nimport formes;\nmethod main() { println(COTE); }") == "import plan;\nmethod main() { println(COTE); }");
    check(corrected("import plan; // là\nmethod main() { }") == " // là\nmethod main() { }");
    check(corrected("import plan;\r\nimport plan;\r\nmethod main() { println(COTE); }") == "import plan;\r\nmethod main() { println(COTE); }");
    check(corrected("method main() { var a = 1; for (var i = a; i < 3; i++) { } }") == "method main() { let a = 1; for (var i = a; i < 3; i++) { } }");
    let same = "method main() { let a = readFile(\"x\"); var b = 1; b++; }";
    check(corrected(same) == same);
}

test "ajoute les cas qui manquent" {
    let main = (body: string) => "import plan;\nmethod(int) f(s: Sens, n: int?) {\n    ${body}\n}\nmethod main() { }";
    check(corrected(main("return match (s) { Haut => 1; };")) == main("return match (s) { Haut => 1; Bas => 0; };"));
    check(corrected(main("match (s) {\n        Haut => { }     // oui\n    }\n    return 1;"))
        == main("match (s) {\n        Haut => { }     // oui\n        Bas => { }\n    }\n    return 1;"));
    check(corrected(main("return match (n) { 1 => 2; };")) == main("return match (n) { 1 => 2; else => 0; };"));
}

test "écrit les méthodes qui manquent" {
    let start = "interface Forme { method(Sens?) sens(p: Point[]); method dessine(); }\n";
    let text = "import plan;\n${start}class Rond implements Forme { }\nmethod main() { }";
    check(corrected(text) == text.replace("Forme { }", "Forme {\n    method(Sens?) sens(p: Point[]) {\n        return null;\n    }\n\n"
        + "    method dessine() {\n    }\n}"));
    // Un type que ce fichier n'importe pas, ou dont il porte déjà le nom.
    let other = (own: string) => corrected("import formes;\n\n${own}class A implements Dessin {\n}\nmethod main() { }");
    let given = (own: string, name: string) => "import formes;\nimport plan;\n\n${own}class A implements Dessin {\n    method(${name}) centre() {\n"
        + "        return ${name} { x: 0 };\n    }\n}\nmethod main() { }";
    check(other("") == given("", "Point"));
    check(other("struct Point { z: int; }\n") == given("struct Point { z: int; }\n", "plan.Point"));
}
