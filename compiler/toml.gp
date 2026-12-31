// Lit gallop.toml et gallop.lock, écrits en TOML : des lignes « nom = valeur », rangées au besoin sous un [titre].
// Ce qui ne sert à aucun projet n'est pas compris : les noms.à.points, les [[titres doubles]], les textes sur plusieurs lignes.
import lexer;
import source;

enum TomlKind {
    Text(text: string),
    Table(entries: TomlEntry[]),    // { nom = valeur, ... }
    List(values: TomlValue[]),      // [valeur, ...]
    Other,                          // un nombre, une date, true ou false : gallop n'en fait rien
}

class TomlValue {
    let kind: TomlKind;
    let span: Span;

    method(string?) text() { return if (kind is Text(text)) text else null; }
    method(TomlEntry[]?) entries() { return if (kind is Table(entries)) entries else null; }
    method(TomlValue[]?) values() { return if (kind is List(values)) values else null; }
}

class TomlEntry {
    let name: string;
    let span: Span;             // de son nom
    let value: TomlValue;
}

class TomlTable {
    let name: string;           // vide pour ce qui précède le premier [titre]
    let span: Span;             // de son titre
    let entries: TomlEntry[] = [];
}

method(TomlEntry?) entryNamed(entries: TomlEntry[], name: string) { return entries.find(e => e.name == name); }

// S'arrête à la première faute, qu'il signale.
method(TomlTable[]) readToml(source: Source) {
    let reader = TomlReader { source: source, text: source.text };
    reader.run();
    return reader.tables;
}

private class TomlReader {
    let source: Source;
    let text: string;
    let tables: TomlTable[] = [TomlTable { name: "", span: Span { start: 0, length: 0 } }];
    var pos: int = 0;
    var isBroken: bool = false;

    method run() {
        while (!isBroken) {
            skipBlank(true);
            if (pos == text.length) { return; }
            if (at('[')) { readTitle(); } else { addEntry(tables.last().entries); }
            skipBlank(false);
            if (!isBroken && pos < text.length && !at('\n')) { fail(pos, "Une ligne ne contient qu'une seule valeur."); }
        }
    }

    method(bool) at(c: char) { return pos < text.length && text[pos] == c; }

    method(bool) accept(c: char) {
        if (isBroken || !at(c)) { return false; }
        pos++;
        return true;
    }

    method expect(c: char, context: string) { if (!accept(c)) { fail(pos, "Il manque « ${c} » ${context}."); } }

    method fail(start: int, message: string) { fail(Span { start: start, length: 1 }, message); }

    method fail(span: Span, message: string) {
        if (!isBroken) { source.error(span, message); }
        isBroken = true;
    }

    method(Span) since(start: int) { return Span { start: start, length: pos - start }; }

    // Les espaces et les commentaires, et avec `hasLines` les fins de ligne.
    method skipBlank(hasLines: bool) {
        while (pos < text.length) {
            if (at('#')) { while (pos < text.length && !at('\n')) { pos++; } }
            else if (at(' ') || at('\t') || at('\r') || hasLines && at('\n')) { pos++; }
            else { return; }
        }
    }

    method readTitle() {
        let start = pos;
        pos++;
        if (at('[')) { fail(pos, "Gallop ne lit pas les [[titres doubles]]."); return; }
        skipBlank(false);
        let name = readName("Il manque un nom entre les crochets.");
        skipBlank(false);
        expect(']', "après ce titre");
        if (tables.any(t => t.name == name && name != "")) { fail(since(start), "Le titre [${name}] est déjà écrit plus haut."); }
        tables.push(TomlTable { name: name, span: since(start) });
    }

    method addEntry(entries: TomlEntry[]) {
        let start = pos;
        let name = readName("Il manque un nom.\nSolution : écris « nom = \"valeur\" ».");
        let span = since(start);
        skipBlank(false);
        if (at('.')) { fail(pos, "Gallop ne lit pas les noms à points.\nSolution : écris « [${name}] » sur une ligne, puis ce qu'il contient."); }
        expect('=', "après « ${name} »");
        skipBlank(false);
        let value = readValue();
        if (entryNamed(entries, name) != null) { fail(span, "« ${name} » est déjà écrit plus haut."); }
        if (!isBroken) { entries.push(TomlEntry { name: name, span: span, value: value }); }
    }

    method(string) readName(missing: string) {
        if (at('"') || at('\'')) { return readText(); }
        let start = pos;
        while (pos < text.length && isInTomlName(text[pos])) { pos++; }
        if (pos == start) { fail(pos, missing); }
        return text.substring(start, pos);
    }

    method(TomlValue) readValue() {
        let start = pos;
        var kind = TomlKind.Other;
        if (at('"') || at('\'')) { kind = TomlKind.Text(readText()); }
        else if (accept('{')) {
            let entries: TomlEntry[] = [];
            readItems('}', () => addEntry(entries));
            kind = TomlKind.Table(entries);
        } else if (accept('[')) {
            let values: TomlValue[] = [];
            readItems(']', () => values.push(readValue()));
            kind = TomlKind.List(values);
        } else {
            while (pos < text.length && (isInTomlName(text[pos]) || text[pos] is '.' or ':' or '+')) { pos++; }
            let word = text.substring(start, pos);
            if (word == "") { fail(pos, "Il manque une valeur, comme \"1.2.0\"."); }
            else if (word != "true" && word != "false" && !isDigit(word[0]) && word[0] != '-' && word[0] != '+' || word.split('.').length > 2) {
                fail(since(start), "Un texte s'écrit entre guillemets.\nSolution : écris « \"${word}\" ».");
            }
        }
        return TomlValue { kind: kind, span: since(start) };
    }

    // Ce que contiennent des accolades ou des crochets, au besoin sur plusieurs lignes.
    method readItems(end: char, readItem: () => void) {
        skipBlank(true);
        while (!isBroken && pos < text.length && !at(end)) {
            readItem();
            skipBlank(true);
            if (!accept(',')) { break; }
            skipBlank(true);
        }
        expect(end, "ou « , » après cette valeur");
    }

    // Entre '...', tout est gardé tel quel.
    method(string) readText() {
        let start = pos;
        let quote = text[pos];
        pos++;
        if (at(quote) && pos + 1 < text.length && text[pos + 1] == quote) {
            fail(start, "Gallop ne lit pas les textes sur plusieurs lignes.");
            return "";
        }
        var value = "";
        while (pos < text.length && !at(quote) && !at('\n')) {
            var c = text[pos];
            pos++;
            if (c == '\\' && quote == '"' && pos < text.length) {
                c = match (text[pos]) { 'n' => '\n'; 't' => '\t'; '"' => '"'; '\\' => '\\'; else => ' '; };
                if (c == ' ') { fail(Span { start: pos - 1, length: 2 }, "Après « \\ », Gallop ne lit ici que « n », « t », « \" » et « \\ »."); }
                pos++;
            }
            value += c;
        }
        if (!accept(quote)) { fail(start, "Il manque « ${quote} » pour fermer ce texte."); }
        return value;
    }
}

private method(bool) isInTomlName(c: char) { return isInName(c) || c == '-'; }

// --- Écriture -----------------------------------------------------------------------
// Le reste du fichier, écrit à la main avec ses commentaires, ne change pas.

method(string) quoteToml(text: string) {
    return "\"" + text.replace("\\", "\\\\").replace("\"", "\\\"").replace("\n", "\\n").replace("\t", "\\t") + "\"";
}

method(string) replaceIn(text: string, span: Span, by: string) {
    return text.substring(0, span.start) + by + text.substring(span.end());
}

// Ajoute cette ligne à la fin de ce [titre], lui-même ajouté au besoin.
method(string) addLine(text: string, tables: TomlTable[], title: string, line: string) {
    let table = tables.find(t => t.name == title);
    if (table == null) {
        let start = text.trim();
        return "${text.substring(0, text.indexOf(start)! + start.length)}${if (start == "") "" else "\n\n"}[${title}]\n${line}\n";
    }
    let count = table.entries.length;
    let end = lineEnd(text, if (count > 0) table.entries[count - 1].value.span.end() else table.span.end());
    return "${text.substring(0, end)}\n${line}${if (end == text.length) "\n" else text.substring(end)}";
}

// Ajoute cette ligne avant le premier [titre].
method(string) addFirst(text: string, tables: TomlTable[], line: string) {
    let first = tables[0].entries;
    if (first.length == 0) { return "${line}\n${if (text.trim() == "") "" else "\n"}${text}"; }
    let end = lineEnd(text, first.last().value.span.end());
    return "${text.substring(0, end)}\n${line}${if (end == text.length) "\n" else text.substring(end)}";
}

// Retire les lignes de cette entrée.
method(string) removeEntry(text: string, entry: TomlEntry) {
    var start = entry.span.start;
    while (start > 0 && text[start - 1] != '\n') { start--; }
    let end = lineEnd(text, entry.value.span.end());
    return text.substring(0, start) + text.substring(min(end + 1, text.length));
}

private method(int) lineEnd(text: string, from: int) {
    var end = from;
    while (end < text.length && text[end] != '\n') { end++; }
    return end;
}

// --- Tests --------------------------------------------------------------------------

private let EXAMPLE = """
    # Mon jeu
    name = "mon-jeu"   # son nom
    version = '1.0.0'

    [packages]
    couleurs = { git = "https://exemple.fr/zoe/couleurs",
                 version = "1.2.0" }    # les teintes
    outils = { path = "../outils", }

    [autre]
    a = [1, 2.5, [true, "x"], { b = -3 }]
    d = 2026-12-24T10:00:00
    """;

private method(Source) tomlOf(text: string) { return Source { path: "gallop.toml", text: text }; }

private method(string) errorsIn(text: string) {
    let source = tomlOf(text);
    readToml(source);
    return source.report.messages.map(m => "${m.span.start}+${m.span.length} ${m.text}").join(" ; ");
}

test "lit un fichier TOML" {
    let source = tomlOf(EXAMPLE);
    let tables = readToml(source);
    check(source.report.errors == 0);
    check(tables.map(t => t.name) == ["", "packages", "autre"]);
    check(tables[0].entries.map(e => "${e.name}=${e.value.text() ?? "?"}") == ["name=mon-jeu", "version=1.0.0"]);
    let packages = tables[1].entries;
    check(packages.map(e => e.name) == ["couleurs", "outils"]);
    check(entryNamed(packages[0].value.entries()!, "version")!.value.text()! == "1.2.0");
    check(entryNamed(packages[1].value.entries()!, "git") == null);
    check(tables[2].entries.map(e => e.name) == ["a", "d"]);
    check(readToml(tomlOf("a = \"\\\"\\\\\\n\\té\""))[0].entries[0].value.text()! == "\"\\\n\té");
    check(readToml(tomlOf(""))[0].entries.length == 0);
    check(readToml(tomlOf("a = 'b'\r\n[c]\r\n"))[0].entries[0].value.text()! == "b");
}

test "signale ce qui n'est pas du TOML" {
    check(errorsIn("a = 1") == "");
    check(errorsIn("a = zoé") == "4+3 Un texte s'écrit entre guillemets.\nSolution : écris « \"zoé\" ».");
    check(errorsIn("a = 1.2.0") == "4+5 Un texte s'écrit entre guillemets.\nSolution : écris « \"1.2.0\" ».");
    check(errorsIn("a") == "1+1 Il manque « = » après « a ».");
    check(errorsIn("a = ") == "4+1 Il manque une valeur, comme \"1.2.0\".");
    check(errorsIn("a = \"b") == "4+1 Il manque « \" » pour fermer ce texte.");
    check(errorsIn("a = 'b\nc'") == "4+1 Il manque « ' » pour fermer ce texte.");
    check(errorsIn("a = 1 b = 2") == "6+1 Une ligne ne contient qu'une seule valeur.");
    check(errorsIn("a = 1\na = 2") == "6+1 « a » est déjà écrit plus haut.");
    check(errorsIn("[a]\n[a]") == "4+3 Le titre [a] est déjà écrit plus haut.");
    check(errorsIn("[a\n") == "2+1 Il manque « ] » après ce titre.");
    check(errorsIn("[]") == "1+1 Il manque un nom entre les crochets.");
    check(errorsIn("a = { b = 1") == "11+1 Il manque « } » ou « , » après cette valeur.");
    check(errorsIn("a = { b = 1, b = 2 }") == "13+1 « b » est déjà écrit plus haut.");
    check(errorsIn("a = [1 2]") == "7+1 Il manque « ] » ou « , » après cette valeur.");
    check(errorsIn("[[a]]") == "1+1 Gallop ne lit pas les [[titres doubles]].");
    check(errorsIn("a.b = 1") == "1+1 Gallop ne lit pas les noms à points.\nSolution : écris « [a] » sur une ligne, puis ce qu'il contient.");
    check(errorsIn("a = \"\"\"b\"\"\"") == "4+1 Gallop ne lit pas les textes sur plusieurs lignes.");
    check(errorsIn("a = \"\\u00e9\"") == "5+2 Après « \\ », Gallop ne lit ici que « n », « t », « \" » et « \\ ».");
    check(errorsIn("= 1") == "0+1 Il manque un nom.\nSolution : écris « nom = \"valeur\" ».");
}

test "modifie un fichier TOML sans toucher au reste" {
    let tables = readToml(tomlOf(EXAMPLE));
    let packages = tables[1].entries;
    let added = addLine(EXAMPLE, tables, "packages", "formes = 1");
    check(added == EXAMPLE.replace("outils\", }\n", "outils\", }\nformes = 1\n"));
    check(addLine("a = 1", readToml(tomlOf("a = 1")), "p", "b = 2") == "a = 1\n\n[p]\nb = 2\n");
    check(addLine("a = 1\n\n\n", readToml(tomlOf("a = 1")), "p", "b = 2") == "a = 1\n\n[p]\nb = 2\n");
    check(addLine("", readToml(tomlOf("")), "p", "b = 2") == "[p]\nb = 2\n");
    check(addLine("[p] # ici", readToml(tomlOf("[p] # ici")), "p", "b = 2") == "[p] # ici\nb = 2\n");
    let without = removeEntry(EXAMPLE, packages[0]);
    check(without == EXAMPLE.substring(0, EXAMPLE.indexOf("couleurs")!) + EXAMPLE.substring(EXAMPLE.indexOf("outils =")!));
    check(removeEntry("a = 1", readToml(tomlOf("a = 1"))[0].entries[0]) == "");
    check(removeEntry("a = 1\n  b = 2\nc = 3", readToml(tomlOf("a = 1\n  b = 2\nc = 3"))[0].entries[1]) == "a = 1\nc = 3");
    let version = entryNamed(tables[0].entries, "version")!.value.span;
    check(replaceIn(EXAMPLE, version, quoteToml("1.1.0")) == EXAMPLE.replace("'1.0.0'", "\"1.1.0\""));
    check(addFirst(EXAMPLE, tables, "a = 1") == EXAMPLE.replace("'1.0.0'\n", "'1.0.0'\na = 1\n"));
    check(addFirst("[p]\n", readToml(tomlOf("[p]\n")), "a = 1") == "a = 1\n\n[p]\n");
    check(quoteToml("a\"b\\c") == "\"a\\\"b\\\\c\"");
}
