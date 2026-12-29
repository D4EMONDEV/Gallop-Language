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

private let MAX_ERRORS = 20;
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

    // Retire et renvoie les messages ajoutés depuis qu'il y en avait `count`, dont `before` erreurs.
    method(Message[]) takeBack(count: int, before: int) {
        let taken = messages.slice(count, messages.length);
        while (messages.length > count) { messages.pop(); }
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
        isRepeating = messages.any(m => m.span == message.span && m.text == message.text && m.path == message.path);
        if (isRepeating) { return; }
        messages.push(message);
        if (message.severity == Severity.Error) { errors++; }
    }

    method(bool) isFull() { return errors == limit; } // plus rien n'est noté ensuite

    // Affiche les messages, chacun dans son cadre avec les notes qui le suivent ; false s'il y a trop d'erreurs pour continuer.
    method(bool) print() {
        for (let i, message in messages) {
            if (message.severity == Severity.Note && i > 0) { continue; }
            var end = i + 1;
            while (end < messages.length && messages[end].severity == Severity.Note) { end++; }
            eprintln((if (i > 0) "\n" else "") + render(message, messages.slice(i + 1, end)));
        }
        if (isFull()) { eprintln("\n${errors} erreurs, et je m'arrête là : corrige d'abord celles-ci."); }
        return !isFull();
    }

    method printCount() {
        if (errors > 0) { eprintln("\n${errors} erreur${if (errors > 1) "s" else ""}"); }
    }

    // Le message dans son cadre : l'endroit, la ligne du fichier avec ce dont il parle souligné, puis le texte et les notes.
    method(string) render(message: Message, notes: Message[]) {
        let color = match (message.severity) { Error => "31"; Warning, Advice, Unused => "33"; Note => "36"; };
        let frame = Frame { color: color, isColored: colored ?? Ink.isColored() };
        frame.open(match (message.severity) { Error => "Erreur"; Warning => "Attention"; Advice, Unused => "Conseil"; Note => "Note"; }, message.place());
        frame.code(message.excerpt());
        frame.say(message.text);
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
    check(source.report.render(all[0], [all[1]]) == """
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
