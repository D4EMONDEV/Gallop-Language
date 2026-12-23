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
