// Un fichier source, et les messages à son sujet.
import display;
import system;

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

enum Severity { Error, Warning, Unused, Note }  // Unused : cela ne sert à rien ; une note complète le message qui la précède

// Un message, et la portion de fichier dont il parle.
struct Message {
    severity: Severity;
    path: string;
    content: string;    // tout le texte de ce fichier
    span: Span;
    text: string;
}

// Les messages de tout le programme, dans l'ordre où ils ont été trouvés.
class Report {
    let messages: Message[] = [];
    var errors: int = 0;
    var found: int = 0;         // de même, avec celles qui étaient déjà notées
    var limit: int = MAX_ERRORS;
    var isRepeating: bool = false;  // la dernière erreur était déjà notée : ses notes le sont aussi
    var colored: bool? = null;  // null : pas encore demandé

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

    // Affiche les messages ; false s'il y a trop d'erreurs pour continuer.
    method(bool) print() {
        for (let message in messages) { eprintln(render(message)); }
        if (isFull()) { eprintln("gallop: trop d'erreurs, arrêt de la compilation"); }
        return !isFull();
    }

    method printCount() {
        if (errors > 0) { eprintln("${errors} ${if (errors > 1) "erreurs" else "erreur"}"); }
    }

    // Les messages sont en couleur sur un terminal. On ne se le demande qu'au premier message.
    method(bool) isColored() {
        let known = colored;
        if (known != null) { return known; }
        let isShown = getEnv("NO_COLOR") == null && areErrorsShown();
        colored = isShown;
        return isShown;
    }

    method(string) paint(text: string, styles: string[]) {
        return if (isColored()) styles.map(s => "\u{1B}[${s}m").join("") + text + "\u{1B}[0m" else text;
    }

    // Le message, puis la ligne du fichier avec l'endroit souligné.
    method(string) render(message: Message) {
        let label = match (message.severity) { Error => "erreur"; Warning, Unused => "attention"; Note => "note"; };
        let color = match (message.severity) { Error => "31"; Warning, Unused => "33"; Note => "36"; };
        let text = message.content;
        let span = message.span;
        let start = span.start;
        var lineStart = start;
        while (lineStart > 0 && text[lineStart - 1] != '\n') { lineStart--; }
        var lineEnd = start;
        while (lineEnd < text.length && text[lineEnd] != '\n' && text[lineEnd] != '\r') { lineEnd++; }
        var line = 1;
        for (let i in 0..<start) {
            if (text[i] == '\n') { line++; }
        }

        var blank = "";
        for (let i in lineStart..<start) { blank += if (text[i] == '\t') '\t' else ' '; }
        var underline = "^";
        for (var i = start + 1; i < start + span.length && i < lineEnd; i++) { underline += '~'; }

        let margin = repeat(' ', "${line}".length);
        return "${paint(label, ["1", color])}: ${paint(message.text, ["1"])}\n"
            + "${margin} --> ${message.path}:${line}:${start - lineStart + 1}\n"
            + " ${line} | ${text.substring(lineStart, lineEnd)}\n"
            + " ${margin} | ${blank}${paint(underline, [color])}";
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
    return if (fileExists(path)) "impossible de lire « ${path} » (droits d'accès ?)"
        else "fichier introuvable : « ${path} »";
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

method(string) caseHint(real: string) { return " ; il s'appelle « ${real} », et les majuscules comptent"; }

private method(string) repeat(c: char, count: int) {
    var text = "";
    for (let i in 0..<count) { text += c; }
    return text;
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
    source.error(16, 3, "nom refusé");
    check(source.report.errors == 1);
    check(source.report.render(source.report.messages[0]) == """
        erreur: nom refusé
          --> jeu.gp:2:6
         2 | \tlet été = 2;
           | \t    ^~~
        """);
}

test "souligne seulement la première ligne d'une portion" {
    let source = Source { path: "jeu.gp", text: "abc\ndef" };
    source.report.colored = false;
    source.warning(Span { start: 1, length: 6 }, "trop long");
    check(source.report.render(source.report.messages[0]).endsWith(" 1 | abc\n   |  ^~"));
    check(source.report.errors == 0);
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
