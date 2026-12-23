// Un fichier source, et les messages à son sujet.

// Portion d'un fichier, en caractères.
struct Span {
    start: int;
    length: int;
}

// Du début de l'une à la fin de l'autre.
method(Span) join(first: Span, last: Span) {
    let end = last.start + last.length;
    if (end <= first.start) { return first; }
    return Span { start: first.start, length: end - first.start };
}

// Les messages de tout le programme, dans l'ordre où ils ont été trouvés.
class Report {
    let messages: string[] = [];
    let maxErrors: int = 20;
    var errors: int = 0;
    var colored: bool? = null;  // null : pas encore demandé

    method(bool) isFull() { return errors == maxErrors; } // plus rien n'est noté ensuite

    // Affiche les messages ; false s'il y a trop d'erreurs pour continuer.
    method(bool) print() {
        for (let message in messages) { eprintln(message); }
        if (isFull()) { eprintln("gallop: trop d'erreurs, arrêt de la compilation"); }
        return !isFull();
    }

    method printCount() {
        if (errors > 0) { eprintln("${errors} ${if (errors > 1) "erreurs" else "erreur"}"); }
    }

    // Les messages sont en couleur sur un terminal. La commande « test -t 2 » dit si la sortie d'erreur en est un ; elle
    // n'est lancée qu'au premier message.
    method(bool) isColored() {
        let known = colored;
        if (known != null) { return known; }
        let exitCode = if (getEnv("NO_COLOR") == null) runProgram("test", ["-t", "2"]) else null;
        let isTerminal = exitCode != null && exitCode == 0;
        colored = isTerminal;
        return isTerminal;
    }

    method(string) paint(text: string, styles: string[]) {
        return if (isColored()) styles.map(s => "\u{1B}[${s}m").join("") + text + "\u{1B}[0m" else text;
    }
}

class Source {
    let path: string;
    let text: string;
    let report: Report = Report { };

    method error(span: Span, message: string) {
        describe("erreur", "31", span, message);
        if (!report.isFull()) { report.errors++; }
    }

    method error(start: int, length: int, message: string) { error(Span { start: start, length: length }, message); }
    method warning(span: Span, message: string) { describe("attention", "33", span, message); }
    method note(span: Span, message: string) { describe("note", "36", span, message); }

    // Le message, puis la ligne du fichier avec l'endroit souligné.
    method describe(label: string, color: string, span: Span, message: string) {
        if (report.isFull()) { return; }
        let start = span.start;
        var lineStart = start;
        while (lineStart > 0 && text[lineStart - 1] != '\n') { lineStart--; }
        var lineEnd = start;
        while (lineEnd < text.length && text[lineEnd] != '\n' && text[lineEnd] != '\r') { lineEnd++; }
        var line = 1;
        for (var i = 0; i < start; i++) {
            if (text[i] == '\n') { line++; }
        }

        var blank = "";
        for (var i = lineStart; i < start; i++) { blank += if (text[i] == '\t') '\t' else ' '; }
        var underline = "^";
        for (var i = start + 1; i < start + span.length && i < lineEnd; i++) { underline += '~'; }

        let margin = repeat(' ', "${line}".length);
        report.messages.push("${report.paint(label, ["1", color])}: ${report.paint(message, ["1"])}\n"
            + "${margin} --> ${path}:${line}:${start - lineStart + 1}\n"
            + " ${line} | ${text.substring(lineStart, lineEnd)}\n"
            + " ${margin} | ${blank}${report.paint(underline, [color])}");
    }
}

// Pourquoi ce fichier, que readFile n'a pas pu lire, est refusé.
method(string) readProblem(path: string) {
    return if (fileExists(path)) "impossible de lire « ${path} » (droits d'accès ?)"
        else "fichier introuvable : « ${path} »";
}

private method(string) repeat(c: char, count: int) {
    var text = "";
    for (var i = 0; i < count; i++) { text += c; }
    return text;
}
