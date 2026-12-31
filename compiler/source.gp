// Un fichier source, et les messages à son sujet.
import display;
import frame;

// Portion d'un fichier, en caractères.
struct Span {
    start: int;
    length: int;

    method(int) end() { return start + length; }
}

// Du début de l'une à la fin de l'autre.
method(Span) join(first: Span, last: Span) {
    let end = last.end();
    if (end <= first.start) { return first; }
    return Span { start: first.start, length: end - first.start };
}

private let MAX_ERRORS = 20;    // différentes : la même, plusieurs fois, ne compte qu'une fois
private let MAX_LINES = 8;      // où l'on dit qu'une erreur revient
private let LINE_ROOM = 72;     // d'une ligne de code montrée dans un message

// Advice : c'est juste, mais s'écrirait mieux. Unused : cela ne sert à rien. Une note complète le message qui la précède.
enum Severity { Error, Warning, Advice, Unused, Note }

// Un message, et la portion de fichier dont il parle.
struct Message {
    severity: Severity;
    path: string;
    content: string;    // tout le texte de ce fichier
    span: Span;
    text: string;

    // jeu.gp:8:9
    method(string) place() {
        var line = 1;
        for (let i in 0..<span.start) { if (content[i] == '\n') { line++; } }
        return "${path}:${line}:${span.start - lineStart(content, span) + 1}";
    }

    method(string[]) excerpt() { return excerptOf(content, span); }

    // Le même texte dans le même fichier : une erreur qui revient.
    method(string) kind() { return "${path}\n${text}"; }
}

// Un message, ses notes, et là où le même revient, avec les mêmes notes.
struct Grouped {
    message: Message;
    notes: Message[];
    again: int[];

    // « Pareil aux lignes 5, 6 et 12. »
    method(string) whereAgain() {
        if (again.length == 0) { return ""; }
        let starts = again + [message.span.start];
        starts.sort();
        let lines: int[] = [];
        var own = 0;
        var line = 1;
        var at = 0;
        for (let start in starts) {
            while (at < start) { if (message.content[at] == '\n') { line++; } at++; }
            if (start == message.span.start) { own = line; }
            if (lines.length == 0 || lines.last() != line) { lines.push(line); }
        }
        lines.removeAt(lines.indexOf(own)!);
        if (lines.length == 0) { return "Pareil ailleurs sur cette ligne."; }
        if (lines.length == 1) { return "Pareil à la ligne ${lines[0]}."; }
        let isLong = lines.length > MAX_LINES + 1;
        let named = if (isLong) MAX_LINES else lines.length - 1;
        return "Pareil aux lignes ${lines.slice(0, named).map(l => string(l)).join(", ")} et ${if (isLong) "${lines.length - named} autres" else "${lines.last()}"}.";
    }
}

private method(int) lineStart(content: string, span: Span) {
    var at = span.start;
    while (at > 0 && content[at - 1] != '\n') { at--; }
    return at;
}

// La ligne de cet endroit, sans ce qui la décale, puis de quoi le souligner. Une très longue ligne est coupée autour de lui.
method(string[]) excerptOf(content: string, span: Span) {
    var from = lineStart(content, span);
    while (from < span.start && content[from] is ' ' or '\t') { from++; }
    var to = span.start;
    while (to < content.length && !(content[to] is '\n' or '\r')) { to++; }
    let isCutBefore = to - from > LINE_ROOM && span.start - from > LINE_ROOM / 2;
    if (isCutBefore) { from = max(from, min(span.start - LINE_ROOM / 3, to - LINE_ROOM)); }
    let isCutAfter = to - from > LINE_ROOM;
    if (isCutAfter) { to = from + LINE_ROOM; }
    var under = if (isCutBefore) "  " else "";
    for (let i in from..<span.start) { under += if (content[i] == '\t') '\t' else ' '; }
    under += "^";
    for (var i = span.start + 1; i < span.end() && i < to; i++) { under += '^'; }
    let line = content.substring(from, to);
    return [(if (isCutBefore) "… " else "") + line + (if (isCutAfter) " …" else ""), under];
}

// Les messages de tout le programme, dans l'ordre où ils ont été trouvés.
class Report {
    let messages: Message[] = [];
    var errors: int = 0;
    var found: int = 0;         // de même, avec celles qui étaient déjà notées
    var limit: int = MAX_ERRORS;
    var isRepeating: bool = false;  // la dernière erreur était déjà notée : ses notes le sont aussi
    var colored: bool? = null;  // null : seulement sur un terminal
    private let noted: bool[string] = [];   // chaque message, à son endroit
    private let kinds: int[string] = [];    // combien de fois revient chaque erreur

    // Retire et renvoie les messages ajoutés depuis qu'il y en avait `count`, dont `before` erreurs.
    method(Message[]) takeBack(count: int, before: int) {
        let taken = messages.slice(count, messages.length);
        for (let m in taken) {
            messages.pop();
            if (m.severity == Severity.Note) { continue; }
            noted.remove(placed(m));
            if (m.severity == Severity.Error) { kinds[m.kind()] = (kinds[m.kind()] ?? 0) - 1; }
        }
        errors = before;
        return taken;
    }

    method add(message: Message) {
        if (message.severity == Severity.Error) { found++; }
        if (isFull()) { return; }
        if (message.severity == Severity.Note) {
            if (!isRepeating) { messages.push(message); }
            return;
        }
        let place = placed(message);
        isRepeating = noted.contains(place);
        if (isRepeating) { return; }
        noted[place] = true;
        messages.push(message);
        if (message.severity != Severity.Error) { return; }
        let count = kinds[message.kind()] ?? 0;
        kinds[message.kind()] = count + 1;
        if (count == 0) { errors++; }
    }

    private static method(string) placed(m: Message) { return "${m.span.start}+${m.span.length} ${m.kind()}"; }

    method(bool) isFull() { return errors == limit; } // plus rien n'est noté ensuite

    // Chaque message avec les notes qui le suivent. Une erreur qui revient n'y est qu'une fois.
    method(Grouped[]) grouped() {
        let found: Grouped[] = [];
        let ranks: int[string] = [];
        for (let i, message in messages) {
            if (message.severity == Severity.Note && i > 0) { continue; }
            var end = i + 1;
            while (end < messages.length && messages[end].severity == Severity.Note) { end++; }
            let notes = messages.slice(i + 1, end);
            if (message.severity == Severity.Error) {
                let same = message.kind() + notes.map(n => "\n" + placed(n)).join("");
                if (let rank = ranks[same]) { found[rank].again.push(message.span.start); continue; }
                ranks[same] = found.length;
            }
            found.push(Grouped { message: message, notes: notes, again: [] });
        }
        return found;
    }

    private method(int) count(all: Grouped[]) { return all.filter(s => s.message.severity == Severity.Error).length; }

    // Affiche les messages, chacun dans son cadre ; false s'il y a trop d'erreurs pour continuer.
    method(bool) print() {
        let all = grouped();
        for (let i, s in all) { eprintln((if (i > 0) "\n" else "") + render(s.message, s.notes, s.whereAgain())); }
        if (isFull()) { eprintln("\n${count(all)} erreurs, et je m'arrête là : corrige d'abord celles-ci."); }
        return !isFull();
    }

    method printCount() {
        let count = max(errors, count(grouped()));    // `errors` compte aussi un fichier que l'on n'a pas pu lire
        if (count > 0) { eprintln("\n${count} erreur${if (count > 1) "s" else ""}"); }
    }

    // Le message dans son cadre : l'endroit, la ligne du fichier avec ce dont il parle souligné, puis le texte, où il revient, et les notes.
    method(string) render(message: Message, notes: Message[], again: string) {
        let color = match (message.severity) { Error => "31"; Warning, Advice, Unused => "33"; Note => "36"; };
        let frame = Frame { color: color, isColored: colored ?? Ink.isColored() };
        frame.open(match (message.severity) { Error => "Erreur"; Warning => "Attention"; Advice, Unused => "Conseil"; Note => "Note"; }, message.place());
        frame.code(message.excerpt());
        frame.say(message.text);
        frame.add(again);
        for (let n in notes) { frame.note(n.place(), n.text, n.excerpt()); }
        return frame.close();
    }
}

class Source {
    let path: string;
    let text: string;
    let report: Report = Report { };
    let isSilent: bool = false;     // celui d'un paquet, que l'on ne corrigera pas soi-même : seules ses erreurs comptent

    method error(span: Span, message: string) { add(Severity.Error, span, message); }

    method error(start: int, length: int, message: string) { error(Span { start: start, length: length }, message); }
    method warning(span: Span, message: string) { add(Severity.Warning, span, message); }
    method note(span: Span, message: string) { add(Severity.Note, span, message); }

    method add(severity: Severity, span: Span, message: string) {
        if (isSilent && severity is Warning or Unused) { report.isRepeating = true; return; }    // ses notes non plus
        report.add(Message { severity: severity, path: path, content: text, span: span, text: message });
    }
}

// Pourquoi ce fichier, que readFile n'a pas pu lire, est refusé.
method(string) readProblem(path: string) {
    return if (fileExists(path)) "Je n'arrive pas à lire « ${path} ».\nSolution : vérifie que tu as le droit de le lire."
        else "Je ne trouve pas le fichier « ${path} ».";
}

// Le nom qu'a vraiment ce fichier de ce dossier, si seules les majuscules changent ; null s'il s'appelle bien ainsi, ou s'il n'existe pas.
// Windows ne les distingue pas : un programme qui s'y trompe ne se construirait plus ailleurs.
method(string?) otherCase(folder: string, written: string) {
    let found: string[] = [];
    var place = folder;
    for (let part in written.split('/')) {
        let files = listFolder(if (place == "") "." else place) ?? return null;
        let isSo = part is "." or ".." || files.contains(part);
        let real = if (isSo) part else files.find(f => f.toLower() == part.toLower()) ?? return null;
        found.push(real);
        place += real + "/";
    }
    let real = found.join("/");
    return if (real == written) null else real;
}

method(string) caseHint(real: string, fix: string?) {
    return "\nPourquoi : il s'appelle « ${real} », et les majuscules comptent." + (if (fix != null) "\nSolution : écris « ${fix} »." else "");
}

test "réunit deux portions" {
    let first = Span { start: 2, length: 3 };
    check(join(first, Span { start: 8, length: 4 }) == Span { start: 2, length: 10 });
    check(join(first, first) == first);
    check(join(first, Span { start: 0, length: 2 }) == first);
    check(join(Span { start: 8, length: 4 }, first) == Span { start: 8, length: 4 }); // rien n'a été lu entre les deux
}

test "montre la ligne et souligne l'endroit" {
    let source = Source { path: "jeu.gp", text: "let a = 1;\n\tlet été = 2;\n" };
    source.report.colored = false;
    source.error(16, 3, "Ce nom ne va pas.\nSolution : change-le.");
    source.note(Span { start: 4, length: 1 }, "Le premier est ici");
    check(source.report.errors == 1);
    let all = source.report.messages;
    check(source.report.render(all[0], [all[1]], "") == """
        ╭─ Erreur ── jeu.gp:2:6
        │
        │  let été = 2;
        │      ^^^
        │  Ce nom ne va pas.
        │
        ├─ jeu.gp:1:5 ── Le premier est ici
        │  let a = 1;
        │      ^
        ╰─ Solution : change-le.
        """);
}

test "souligne seulement la première ligne d'une portion" {
    let source = Source { path: "jeu.gp", text: "abc\ndef" };
    source.warning(Span { start: 1, length: 6 }, "Trop long.");
    check(source.report.messages[0].excerpt() == ["abc", " ^^"]);
    check(source.report.errors == 0);
}

test "coupe une très longue ligne autour de l'endroit" {
    let text = "    " + ["mot"; 60].copy().join(" ") + "\n";
    for (let at in 0..<text.length by 7) {
        let shown = Message { severity: Severity.Error, path: "a.gp", content: text, span: Span { start: at, length: 3 }, text: "" }.excerpt();
        check(shown[0].length <= LINE_ROOM + 4);
        check(shown[0][shown[1].indexOf("^")!] == text[at]);
    }
}

// Trente lignes de quatre signes, et la même erreur au début de celles-ci.
private method(Report) repeated(lines: int[]) {
    let source = Source { path: "jeu.gp", text: ["abc\n"; 30].copy().join("") };
    source.report.colored = false;
    for (let l in lines) { source.error((l - 1) * 4, 3, "Ce nom ne va pas."); }
    return source.report;
}

test "une erreur qui revient n'est montrée qu'une fois, avec ses autres lignes" {
    let again = (lines: int[]) => repeated(lines).grouped().map(s => s.whereAgain());
    check(again([4]) == [""]);
    check(again([4, 4]) == [""]);
    check(again([4, 7]) == ["Pareil à la ligne 7."]);
    check(again([7, 12, 4]) == ["Pareil aux lignes 4 et 12."]);
    check(again((1..10).toArray()) == ["Pareil aux lignes 2, 3, 4, 5, 6, 7, 8, 9 et 10."]);
    check(again((1..30).toArray()) == ["Pareil aux lignes 2, 3, 4, 5, 6, 7, 8, 9 et 21 autres."]);
    let report = repeated([1, 2, 3]);
    check(report.errors == 1 && report.found == 3 && report.messages.length == 3);
    check(report.render(report.messages[0], [], "Pareil aux lignes 2 et 3.") == """
        ╭─ Erreur ── jeu.gp:1:1
        │
        │  abc
        │  ^^^
        │  Ce nom ne va pas.
        │
        │  Pareil aux lignes 2 et 3.
        ╰─
        """);
    // Retirée, puis notée de nouveau.
    let taken = report.takeBack(1, 1);
    check(taken.length == 2 && report.messages.length == 1);
    for (let m in taken) { report.add(m); }
    check(report.messages.length == 3 && report.errors == 1);
}

test "la même erreur avec d'autres notes, ou dans un autre fichier, reste à part" {
    let source = Source { path: "jeu.gp", text: "a a a\nb" };
    for (let at in [0, 2, 4]) { source.error(at, 1, "Déjà pris."); source.note(Span { start: if (at == 4) 0 else 6, length: 1 }, "Ici"); }
    Source { path: "bis.gp", text: "a", report: source.report }.error(0, 1, "Déjà pris.");
    check(source.report.grouped().map(s => "${s.message.place()} ${s.notes.length} ${s.whereAgain()}")
        == ["jeu.gp:1:1 1 Pareil ailleurs sur cette ligne.", "jeu.gp:1:5 1 ", "bis.gp:1:1 0 "]);
    check(source.report.errors == 2);
}

test "arrête de noter après vingt erreurs" {
    let source = Source { path: "jeu.gp", text: "x" };
    source.report.colored = false;
    for (let i in 1..25) { source.error(0, 1, "erreur ${i}"); }
    check(source.report.isFull());
    check(source.report.errors == MAX_ERRORS);
    check(source.report.messages.length == MAX_ERRORS);
}

// Un fichier du programme, pour les générateurs.
struct SourceFile {
    path: string;
    text: string;
    places: Places;
    isLibrary: bool;                        // fourni par le langage
}
