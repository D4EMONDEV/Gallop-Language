// Ce que partagent les programmes qui affichent jetons et arbre.
import source;

// Traduit les positions d'un texte en ligne:colonne+longueur.
class Places {
    let lineStarts: int[] = [0];

    constructor(text: string) {
        var i = 0;
        for (let c in text) {
            i++;
            if (c == '\n') { lineStarts.push(i); }
        }
    }

    // Le rang de la ligne où commence cette portion, à partir de 0.
    method(int) row(span: Span) {
        var low = 0;                    // la ligne cherchée est entre low compris et high exclu
        var high = lineStarts.length;
        while (high - low > 1) {
            let middle = (low + high) / 2;
            if (lineStarts[middle] <= span.start) { low = middle; } else { high = middle; }
        }
        return low;
    }

    // Où commence cette ligne, dans le texte.
    method(int) start(span: Span) { return lineStarts[row(span)]; }

    method(string) of(span: Span) {
        let row = row(span);
        return "${row + 1}:${span.start - lineStarts[row] + 1}+${span.length}";
    }
}

// Texte entre guillemets, sur une seule ligne.
method(string) quoted(text: string) {
    let parts: string[] = [];
    for (let c in text) {
        parts.push(match (c) {
            '\n' => "\\n";
            '\t' => "\\t";
            '\r' => "\\r";
            '\0' => "\\0";
            '"' => "\\\"";
            '\\' => "\\\\";
            else => "${c}";
        });
    }
    return "\"" + parts.join("") + "\"";
}

test "traduit une position en ligne et colonne" {
    let places = Places("un\n\ntrois");
    check(places.of(Span { start: 0, length: 2 }) == "1:1+2");
    check(places.of(Span { start: 2, length: 1 }) == "1:3+1");  // le retour à la ligne finit sa ligne
    check(places.of(Span { start: 3, length: 1 }) == "2:1+1");
    check(places.of(Span { start: 6, length: 3 }) == "3:3+3");
    check(places.row(Span { start: 9, length: 0 }) == 2);
}

test "écrit un texte sur une seule ligne" {
    check(quoted("") == "\"\"");
    check(quoted("dit \"oui\"\n") == "\"dit \\\"oui\\\"\\n\"");
    check(quoted("\t\r\0\\é") == "\"\\t\\r\\0\\\\é\"");
}
