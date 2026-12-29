// Ce que le compilateur sait d'un fichier ouvert dans un éditeur, même quand il contient des erreurs.
import advice;
import checker;
import declarations;
import doubts;
import display;
import json;
import lexer;
import modules;
import names;
import outline;
import project;
import source;
import token;
import typed;

class Analysis {
    let path: string;
    let text: string;
    let tokens: Token[];
    let messages: Message[];    // les mêmes que « gallop check »
    let program: Declarations;
    let checker: Checker;       // `program` ne le garde pas lui-même
    let typed: TypedProgram;

    let report: Report;         // tous les messages, même ceux que cause seulement une erreur d'avant
    private let known: Names[Module] = [];

    method(Module) module() { return program.modules[0]; }

    // Ce que désigne chacun de ses noms.
    method(Names) names() { return namesIn(module()); }

    // De même pour un autre fichier du même programme.
    method(Names) namesIn(m: Module) {
        let before = known[m];
        if (before != null) { return before; }
        let list = if (m.rank == 0) tokens else Lexer(Source { path: m.source.path, text: m.source.text }).run();
        let names = Names(program, typed, m, list);
        known[m] = names;
        return names;
    }

    // Ce qu'il déclare.
    method(Item[]) outline() { return outlineOf(text, tokens, module().tree); }

    // Le rang du nom situé là, même si l'endroit est juste après lui.
    method(int?) nameAt(offset: int) {
        for (let i, t in tokens) {
            if (t.start > offset) { return null; }
            if (offset <= t.start + t.length && (t.kind == Kind.Name || isRangeType(tokens, i))) { return i; }
        }
        return null;
    }
}

// `openFiles` : le texte des fichiers ouverts, qui passe devant celui du disque. `watch` : une expression à observer.
method(Analysis) analyseFile(path: string, text: string, openFiles: string[string], watch: Watch?) {
    return analyse(Source { path: path, text: text }, openFiles, watch);
}

// De même, sans s'arrêter de noter les erreurs quand il y en a beaucoup.
method(Analysis) analyseProgram(path: string, text: string, openFiles: string[string]) {
    return analyse(Source { path: path, text: text, report: Report { limit: MANY_ERRORS } }, openFiles, null);
}

private let MANY_ERRORS = 100000;

private method(Analysis) analyse(source: Source, openFiles: string[string], watch: Watch?) {
    let path = source.path;
    let text = source.text;
    let report = source.report;
    let tokens = Lexer(Source { path: path, text: text }).run();
    let program = Declarations(Loader(source, projectOf(path, tokens, openFiles, report), openFiles, true).run());
    let checker = Checker(program);
    checker.watch = watch;
    // Après une erreur de syntaxe, « gallop check » s'arrête là. L'éditeur veut quand même connaître les types, mais les
    // messages qui suivent ne seraient que des conséquences.
    let known = if (report.errors > 0) report.messages.copy() else report.messages;
    program.run();
    let typed = checker.run();
    if (report.errors == 0) { doubt(program, typed); advise(checker); }
    return Analysis {
        path: path, text: text, tokens: tokens, messages: known, program: program, checker: checker, typed: typed,
        report: report
    };
}

// Un éditeur ne télécharge pas de paquets : il se contente de ceux qui sont déjà là.
private method(Project) projectOf(path: string, tokens: Token[], openFiles: string[string], report: Report) {
    let folder = projectAround(path) ?? return plainProject(rootOf(path, importsOf(tokens), openFiles), report);
    let project = Project { folder: folder, report: report, canDownload: false };
    project.load();
    return project;
}

private let MAX_PARENTS = 12;

// Le dossier d'où partent les imports d'un programme qui contient ce fichier. C'est le sien si les imports s'y trouvent,
// sinon le plus proche de ceux qui le contiennent : outils/texte.gp peut importer « outils.nombres ».
method(string) rootOf(path: string, imports: string[], openFiles: string[string]) {
    let own = folderOf(path);
    let files = imports.map(name => fileOf(name));
    var folder = own;
    for (let i in 1..MAX_PARENTS) {
        if (files.all(f => openFiles.contains(folder + f) || fileExists(folder + f))) { return folder; }
        if (folder.length < 2) { break; }
        folder = folderOf(folder.substring(0, folder.length - 1));
    }
    return own;
}

method(string[]) importsOf(tokens: Token[]) {
    let names: string[] = [];
    for (let i, t in tokens) {
        if (t.kind != Kind.Import) { continue; }
        var name = "";
        for (var j = i + 1; tokens[j].kind == Kind.Dot || tokens[j].text != ""; j++) {
            name += if (tokens[j].kind == Kind.Dot) "." else tokens[j].text;
        }
        if (name != "") { names.push(name); }
    }
    return names;
}

// --- Positions ----------------------------------------------------------------------

private let WIDE = '\u{10000}'; // à partir de là, un caractère compte pour deux

// Traduit les positions d'un texte comme les éditeurs les comptent : la ligne, puis la colonne en unités de 16 bits.
class Positions {
    let text: string;
    let places: Places;

    constructor(text: string) {
        this.text = text;
        places = Places(text);
    }

    method(Json) of(offset: int) {
        let row = places.row(Span { start: offset, length: 0 });
        var column = 0;
        for (let i in places.lineStarts[row]..<offset) { column += widthOf(text[i]); }
        return Json.Object(["line": jsonOf(row), "character": jsonOf(column)]);
    }

    method(Json) range(span: Span) { return Json.Object(["start": of(span.start), "end": of(span.end())]); }

    // Ce qu'il faut souligner : la première ligne seulement, et jamais un vide, comme là où il manque un « ; ». Le
    // caractère d'avant se voit mieux.
    method(Json) underline(span: Span) {
        let lineEnd = endOfLine(span.start);
        let start = min(span.start, text.length);
        let isBlank = start == lineEnd || text[start] == ' ';
        if (isBlank && start > 0 && text[start - 1] != '\n') { return range(Span { start: start - 1, length: 1 }); }
        return range(Span { start: start, length: max(min(span.end(), lineEnd), start) - start });
    }

    method(int) endOfLine(offset: int) {
        var end = min(offset, text.length);
        while (end < text.length && text[end] != '\n' && text[end] != '\r') { end++; }
        return end;
    }

    // La portion que décrit un « range ».
    method(Span) span(range: Json) {
        let start = offsetOf(range.get("start"));
        return Span { start: start, length: max(offsetOf(range.get("end")) - start, 0) };
    }

    // L'endroit de cette position, ramenée au besoin à la fin de la ligne ou du texte.
    method(int) offsetOf(position: Json) {
        let row = position.get("line").number() ?? 0;
        if (row < 0) { return 0; }
        if (row >= places.lineStarts.length) { return text.length; }
        var offset = places.lineStarts[row];
        var column = position.get("character").number() ?? 0;
        while (column > 0 && offset < text.length && text[offset] != '\n') {
            column -= widthOf(text[offset]);
            offset++;
        }
        return offset;
    }
}

private method(int) widthOf(c: char) { return if (c >= WIDE) 2 else 1; }

test "compte les colonnes comme un éditeur" {
    let positions = Positions("é😀x\nfin");
    check(writeJson(positions.of(2)) == "{\"line\":0,\"character\":3}");
    check(writeJson(positions.of(7)) == "{\"line\":1,\"character\":3}");
    for (let i in 0..7) { check(positions.offsetOf(positions.of(i)) == i); }
    let past = Json.Object(["line": jsonOf(0), "character": jsonOf(99)]);
    check(positions.offsetOf(past) == 3);
    check(positions.offsetOf(Json.Object(["line": jsonOf(9)])) == 7);
}

test "souligne quelque chose de visible" {
    let positions = Positions("ab\ncd\n");
    let underlined = (start: int, length: int) => {
        let range = positions.underline(Span { start: start, length: length });
        return [positions.offsetOf(range.get("start")), positions.offsetOf(range.get("end"))];
    };
    check(underlined(0, 1) == [0, 1]);
    check(underlined(2, 1) == [1, 2]);      // un « ; » manquant après « ab »
    check(underlined(1, 4) == [1, 2]);
    check(underlined(6, 0) == [6, 6]);
    let spaced = Positions("a }").underline(Span { start: 1, length: 1 });
    check(writeJson(spaced.get("start")) == "{\"line\":0,\"character\":0}");
}

test "part du dossier où se trouvent les imports" {
    let files: string[string] = ["/a/outils/nombres.gp": "", "/a/jeu.gp": ""];
    let rootFor = (path: string, text: string) =>
        rootOf(path, importsOf(Lexer(Source { path: path, text: text }).run()), files);
    check(rootFor("/a/outils/texte.gp", "import outils.nombres;") == "/a/");
    check(rootFor("/a/outils/texte.gp", "import nombres;") == "/a/outils/");
    check(rootFor("/a/outils/texte.gp", "import absent;") == "/a/outils/");
    check(rootFor("/a/outils/texte.gp", "") == "/a/outils/");
}
