// Le lexer : texte -> jetons.
import source;
import token;

// Un ${ ouvert, et le texte dont il fait partie.
struct Insert {
    start: int;
    braces: int;        // accolades { encore ouvertes dedans
    block: Block?;      // null dans une chaîne d'une seule ligne
}

// Un texte entre """, sur plusieurs lignes. Le décalage à retirer de chacune n'est connu qu'aux """ de fin.
class Block {
    let open: int;                  // position des """ de début
    let parts: BlockPart[] = [];
    var hasError: bool = false;     // une seule erreur par texte : les suivantes en découlent souvent
}

// Ce qui va dans un même jeton StringText.
struct BlockPart {
    token: Token;
    lines: BlockLine[];
}

private let NOT_UTF8 = "Je n'arrive pas à lire ce caractère.\nSolution : enregistre ce fichier en UTF-8.";

struct BlockLine {
    start: int;
    margin: string?;    // espaces et tabulations au début de la ligne ; null pour la suite d'une ligne après un ${...}
    isBlank: bool;      // rien après la marge
    text: string;
}

class Lexer {
    let source: Source;
    let text: string;
    let keywords: Kind[string] = keywordTable();
    let symbols: Kind[string] = symbolTable();
    let tokens: Token[] = [];
    let inserts: Insert[] = [];
    var pos: int = 0;
    private var hasOpenText: bool = false;  // un texte jamais fermé : le guillemet suivant semblerait en ouvrir un autre, à tort

    constructor(source: Source) {
        this.source = source;
        text = source.text;
    }

    // Caractère à une certaine distance de la position ; de code 0 après la fin.
    method(char) peek(offset: int) {
        let i = pos + offset;
        return if (i < text.length) text[i] else '\0';
    }

    method(bool) atEnd() { return pos >= text.length; }

    method error(start: int, message: string) { source.error(start, pos - start, message); }

    method add(kind: Kind, start: int) {
        tokens.push(Token { kind: kind, start: start, length: pos - start });
    }

    method(Token[]) run() {
        while (!atEnd()) {
            let c = peek(0);
            if (c is ' ' or '\t' or '\r' or '\n') { pos++; }
            else if (c == '/' && peek(1) == '/') { skipLine(); }
            else if (c == '/' && peek(1) == '*') { skipBlock(); }
            else if (atQuotes()) { openBlock(); }
            else if (c == '"') {
                pos++;
                add(Kind.StringStart, pos - 1);
                readString(pos - 1);
            }
            else if (c == '\'') { readCharacter(); }
            else if (isDigit(c)) { readNumber(); }
            else if (isLetter(c)) { readName(); }
            else { readSymbol(); }
        }
        if (inserts.length > 0) {
            source.error(text.length, 0, "Il manque « } » pour fermer « \${ ».");
        }
        add(Kind.End, pos);
        return tokens;
    }

    method skipLine() {
        while (!atEnd() && peek(0) != '\n') { pos++; }
    }

    method skipBlock() {
        let start = pos;
        pos += 2;
        while (!atEnd()) {
            if (peek(0) == '*' && peek(1) == '/') {
                pos += 2;
                return;
            }
            pos++;
        }
        source.error(start, 2, "Il manque « */ » pour fermer ce commentaire.");
    }

    method skipName() {
        while (isLetter(peek(0)) || isDigit(peek(0))) { pos++; }
    }

    method readName() {
        let start = pos;
        skipName();
        let word = text.substring(start, pos);
        tokens.push(Token {
            kind: keywords.get(word, Kind.Name), start: start, length: pos - start, text: word
        });
    }

    method readNumber() {
        let start = pos;
        var base = 10;
        if (peek(0) == '0') {
            if (peek(1) is 'x' or 'X') { base = 16; }
            if (peek(1) is 'b' or 'B') { base = 2; }
        }
        if (base != 10) { pos += 2; }

        // En base 2 ou 16, la valeur occupe 64 bits sans signe : au-delà de la moitié, un int la voit négative. En base 10, elle va jusqu'à
        // 9223372036854775808, qu'un int voit négatif aussi : parser.gp ne l'accepte qu'après un « - ».
        let limit = match (base) { 2 => 9223372036854775807; 16 => 1152921504606846975; else => 922337203685477580; };
        let lastDigit = match (base) { 2 => 1; 16 => 15; else => 8; };
        var value = 0;
        var overflow = false;
        var isDecimal = false;
        var digits = ""; // sans les « _ »
        while (true) {
            let c = peek(0);
            if (c != '_') {
                let digit = hexValue(c);
                if (digit < 0 || digit >= base) { break; }
                if (value < 0 || value > limit || (value == limit && digit > lastDigit)) { overflow = true; }
                if (base != 10) { value = value << (if (base == 16) 4 else 1) | digit; }
                else if (overflow) { value = 0; }
                else { value = if (value == limit && digit == 8) 1 << 63 else value * 10 + digit; }
                digits += c;
            }
            pos++;
        }
        if (base == 10) {
            if (peek(0) == '.' && isDigit(peek(1))) {
                isDecimal = true;
                digits += '.';
                pos++;
                while (isDigit(peek(0)) || peek(0) == '_') {
                    if (peek(0) != '_') { digits += peek(0); }
                    pos++;
                }
            }
            let signed = peek(1) is '+' or '-';
            if ((peek(0) is 'e' or 'E') && (isDigit(peek(1)) || (signed && isDigit(peek(2))))) {
                isDecimal = true;
                digits += 'e';
                pos++;
                if (signed) {
                    digits += peek(0);
                    pos++;
                }
                while (isDigit(peek(0))) {
                    digits += peek(0);
                    pos++;
                }
            }
        }
        if (isLetter(peek(0)) || isDigit(peek(0)) || digits == "") {
            skipName();
            error(start, "« ${text.substring(start, pos)} » n'est pas un nombre.");
            return;
        }
        if (!isDecimal) {
            tokens.push(Token { kind: Kind.Integer, start: start, length: pos - start, integer: value });
            if (overflow) { error(start, NUMBER_TOO_BIG); }
            return;
        }
        let decimal = digits.toDouble();
        if (decimal == null) {
            add(Kind.Decimal, start);
            error(start, "Ce nombre est trop grand pour un « double ».");
        } else {
            tokens.push(Token { kind: Kind.Decimal, start: start, length: pos - start, decimal: decimal });
        }
    }

    // Lit un échappement et renvoie le caractère désigné, ou null après une erreur.
    method(char?) readEscape() {
        let start = pos;
        pos++; // saute « \ »
        let c = peek(0);
        if (c is '\n' or '\0') { return null; } // l'appelant signalera la fin
        pos++;
        match (c) {
            'n' => return '\n';
            't' => return '\t';
            'r' => return '\r';
            '0' => return '\0';
            '\\', '"', '\'', '$' => return c;
            'u' => {
                let code = readCode();
                if (code == null) {
                    error(start, "Je ne comprends pas ce caractère Unicode.\nSolution : écris-le comme « \\u{1F40E} ».");
                }
                return code;
            }
            else => {
                error(start, "Je ne connais pas ce signe après « \\ ».\nSolution : utilise \\n \\t \\r \\0 \\\\ \\\" \\' \\$ ou \\u{...}, ou double le « \\ ».");
                return null;
            }
        }
    }

    // La partie {1F40E} d'un échappement Unicode.
    method(char?) readCode() {
        if (peek(0) != '{') { return null; }
        pos++;
        var code = 0;
        var digits = 0;
        while (hexValue(peek(0)) >= 0 && digits < 7) {
            code = code * 16 + hexValue(peek(0));
            digits++;
            pos++;
        }
        let isValid = code <= 0x10FFFF && (code < 0xD800 || code > 0xDFFF);
        if (digits == 0 || peek(0) != '}' || !isValid) { return null; }
        pos++;
        return char(code);
    }

    // Lit le contenu d'une chaîne jusqu'au " final ou jusqu'à un ${.
    method readString(open: int) {
        let start = pos;
        var content = "";
        while (true) {
            let c = peek(0);
            if (atEnd() || c == '\n') {
                if (!hasOpenText) { source.error(open, 1, "Il manque « \" » pour fermer ce texte.\nSolution : ajoute-le à la fin de la ligne ; un texte de plusieurs lignes s'écrit entre « \"\"\" »."); }
                hasOpenText = true;
                while (inserts.length > 0) {
                    let block = inserts.pop().block;
                    if (block != null) { // la suite de ce texte n'est pas du code
                        block.hasError = true;
                        readBlock(block, false);
                        return;
                    }
                }
                return;
            }
            if (c == '"' || (c == '$' && peek(1) == '{')) {
                if (content != "") {
                    tokens.push(Token {
                        kind: Kind.StringText, start: start, length: pos - start, text: content
                    });
                }
                if (c == '"') {
                    pos++;
                    add(Kind.StringEnd, pos - 1);
                } else {
                    pos += 2;
                    add(Kind.InsertStart, pos - 2);
                    inserts.push(Insert { start: pos - 2, braces: 0, block: null });
                }
                return;
            }
            if (c == '\\') {
                let escaped = readEscape();
                if (escaped != null) { content += escaped; }
            } else {
                checkEncoding(c);
                content += c;
                pos++;
            }
        }
    }

    // --- Textes sur plusieurs lignes ---

    method(bool) atQuotes() { return peek(0) == '"' && peek(1) == '"' && peek(2) == '"'; }
    method(bool) atInsert() { return peek(0) == '$' && peek(1) == '{'; }

    // Une fin de ligne à cette distance ? Celles de Windows deviennent un simple \n.
    method(bool) atLineEnd(offset: int) {
        return peek(offset) == '\n' || peek(offset) == '\r' && peek(offset + 1) == '\n';
    }

    method skipBlanks() {
        while (peek(0) is ' ' or '\t') { pos++; }
    }

    method blockError(block: Block, start: int, length: int, message: string) {
        if (!block.hasError) { source.error(start, length, message); }
        block.hasError = true;
    }

    method openBlock() {
        let block = Block { open: pos };
        pos += 3;
        skipBlanks();
        let isOpening = atEnd() || atLineEnd(0);
        if (!isOpening && inserts.length > 0) {
            let insert = inserts.last();
            if (insert.block != null) { // ce sont plutôt les """ de fin du texte autour
                source.error(insert.start, 2, "Il manque « } » pour fermer « \${ ».");
                inserts.pop();
                add(Kind.StringEnd, block.open);
                return;
            }
        }
        if (!isOpening) { blockError(block, pos, 1, "Après « \"\"\" », le texte commence à la ligne suivante."); }
        tokens.push(Token { kind: Kind.StringStart, start: block.open, length: 3 });
        if (atLineEnd(0)) {
            skipLineEnd();
            readBlock(block, true);
        } else {
            readBlock(block, false);
        }
    }

    method skipLineEnd() { pos += if (peek(0) == '\r') 2 else 1; }

    // Lit un texte jusqu'aux """ de fin ou jusqu'à un ${. `atLine` : la position est au début d'une ligne.
    method readBlock(block: Block, atLine: bool) {
        let start = pos;
        let lines: BlockLine[] = [];
        var isLine = atLine;
        while (true) {
            let from = pos;
            var margin: string? = null;
            if (isLine) {
                skipBlanks();
                let indent = text.substring(from, pos);
                if (atQuotes()) {
                    endPart(block, start, from, lines);
                    finishBlock(block, indent);
                    closeBlock();
                    return;
                }
                margin = indent;
            }
            let isBlank = atLineEnd(0);
            lines.push(BlockLine {
                start: from, margin: margin, isBlank: isBlank, text: readBlockText(block)
            });
            if (atLineEnd(0)) {
                skipLineEnd();
                isLine = true;
                continue;
            }
            if (atEnd()) {
                blockError(block, block.open, 3, "Il manque « \"\"\" » pour fermer ce texte.");
                while (inserts.length > 0) { inserts.pop(); }
                return;
            }
            endPart(block, start, pos, lines);
            if (atInsert()) {
                inserts.push(Insert { start: pos, braces: 0, block: block });
                pos += 2;
                add(Kind.InsertStart, pos - 2);
            } else {
                blockError(block, pos, 3, "Les « \"\"\" » de fin se placent seuls au début d'une ligne.\nSolution : pour les écrire dans le texte, "
                    + "écris « \\\"\"\" ».");
                closeBlock();
            }
            return;
        }
    }

    // La suite de la ligne, jusqu'à sa fin, un ${ ou des """.
    method(string) readBlockText(block: Block) {
        var content = "";
        while (!atEnd() && !atLineEnd(0) && !atInsert() && !atQuotes()) {
            let c = peek(0);
            if (c == '\\' && atLineEnd(1)) {
                blockError(block, pos, 1, "« \\ » ne peut pas finir une ligne.\nSolution : pour écrire ce signe, écris « \\\\ ».");
                pos++;
            } else if (c == '\\') {
                let escaped = readEscape();
                if (escaped != null) { content += escaped; }
            } else {
                checkEncoding(c);
                content += c;
                pos++;
            }
        }
        return content;
    }

    method endPart(block: Block, start: int, end: int, lines: BlockLine[]) {
        if (end == start) { return; }
        let token = Token { kind: Kind.StringText, start: start, length: end - start };
        tokens.push(token);
        block.parts.push(BlockPart { token: token, lines: lines });
    }

    method closeBlock() {
        pos += 3;
        add(Kind.StringEnd, pos - 3);
    }

    // Retire de chaque ligne le décalage des """ de fin. Une ligne vide peut être plus courte.
    method finishBlock(block: Block, indent: string) {
        for (let part in block.parts) {
            var content = "";
            for (let i, line in part.lines) {
                let margin = line.margin;
                if (margin != null && i > 0) { content += '\n'; }
                if (margin != null && margin.startsWith(indent)) {
                    content += margin.substring(indent.length);
                } else if (margin != null && !line.isBlank) {
                    blockError(block, line.start, margin.length, if (indent.startsWith(margin))
                        "Cette ligne est moins décalée que les « \"\"\" » de fin.\nSolution : déplace-la vers la droite, ou eux vers la gauche."
                            else "Cette ligne et les « \"\"\" » de fin ne sont pas décalés par les mêmes espaces et tabulations.");
                }
                content += line.text;
            }
            part.token.text = content;
        }
    }

    // readFile remplace chaque octet qui n'est pas de l'UTF-8 par ce caractère.
    method checkEncoding(c: char) {
        if (c == '\u{FFFD}') { source.error(pos, 1, NOT_UTF8); }
    }

    // 'a', '\n', 'é'
    method readCharacter() {
        let start = pos;
        let errorsBefore = source.report.errors;
        pos++;
        var first: char? = null;
        var count = 0;
        while (!atEnd() && peek(0) != '\n' && peek(0) != '\'') {
            var c: char? = null;
            if (peek(0) == '\\') {
                c = readEscape();
            } else {
                checkEncoding(peek(0));
                c = peek(0);
                pos++;
            }
            if (first == null) { first = c; }
            count++;
        }
        let closed = peek(0) == '\'';
        if (closed) { pos++; }
        let code = if (first != null) int(first) else 0;
        tokens.push(Token { kind: Kind.Character, start: start, length: pos - start, integer: code });

        if (source.report.errors > errorsBefore) { return; }
        if (!closed) {
            source.error(start, 1, "Il manque « ' » pour fermer ce caractère.");
        } else if (count == 0) {
            error(start, "Il n'y a rien entre ces apostrophes.\nSolution : pour un texte vide, écris « \"\" ».");
        } else if (count > 1) {
            error(start, "Les apostrophes n'entourent qu'un seul caractère.\nSolution : pour un texte, écris « \"...\" ».");
        }
    }

    method readSymbol() {
        let start = pos;
        // Les symboles de deux caractères d'abord : « == » n'est pas deux « = ».
        var kind = if (pos + 2 <= text.length) symbols[text.substring(pos, pos + 2)] else null;
        if (kind != null) {
            pos += 2;
            if (kind == Kind.Otherwise && peek(0) == '=') {
                pos++;
                kind = Kind.OtherwiseAssign;
            }
            if (kind == Kind.ShiftLeft && peek(0) == '=') {
                pos++;
                kind = Kind.ShiftLeftAssign;
            }
            if (kind == Kind.To && peek(0) == '<') {
                pos++;
                kind = Kind.Until;
            }
            add(kind, start);
            return;
        }
        let c = peek(0);
        pos++;
        kind = symbols["${c}"];
        if (kind == null) {
            source.error(start, 1, if (c == '$' && peek(0) == '"') "« $ » est de trop devant un texte.\nSolution : retire-le, et mets chaque valeur dans « \${...} »." else unexpected(c));
            if (c == '#') { while (!(peek(0) is '\n' or '\0')) { pos++; } }       // sans doute un commentaire
            if (c == '`') { while (!(peek(0) is '`' or '\n' or '\0')) { pos++; } if (peek(0) == '`') { pos++; } }
            return;
        }
        if (inserts.length > 0) {
            let last = inserts.length - 1;
            if (kind == Kind.LeftBrace) { inserts[last].braces += 1; }
            if (kind == Kind.RightBrace) {
                if (inserts[last].braces == 0) { // cette accolade ferme le ${
                    let block = inserts.pop().block;
                    add(Kind.InsertEnd, start);
                    if (block != null) { readBlock(block, false); } else { readString(start); }
                    return;
                }
                inserts[last].braces -= 1;
            }
        }
        add(kind, start);
    }
}

private method(string) unexpected(c: char) {
    if (c < ' ') { return "Il y a un caractère invisible ici, le numéro 0x${int(c).toHex(2).toUpper()}.\nSolution : efface-le."; }
    return match (c) {
        '“', '”', '«', '»' => "Ces guillemets ne sont pas ceux de Gallop.\nSolution : écris les textes entre « \" ».";
        '\u{A0}', '\u{202F}' => "Cette espace est insécable.\nSolution : remplace-la par une espace normale.";
        '\u{FFFD}' => NOT_UTF8;
        '#' => "Un commentaire commence par « // ».\nSolution : remplace « # » par « // ».";
        '`' => "Un texte s'écrit entre guillemets.\nSolution : écris « \"...\" », ou « \"\"\" » pour plusieurs lignes.";
        else => "Je ne comprends pas le caractère « ${c} » ici.";
    };
}

// --- Caractères ---------------------------------------------------------------------

method(bool) isDigit(c: char) { return c >= '0' && c <= '9'; }

// Valeur d'un chiffre en base 16 ; -1 si ce n'en est pas un.
private method(int) hexValue(c: char) {
    return match (c) {
        '0'..'9' => int(c) - int('0');
        'a'..'f' => int(c) - int('a') + 10;
        'A'..'F' => int(c) - int('A') + 10;
        else => -1;
    };
}

// Une lettre ou un chiffre d'un nom.
method(bool) isInName(c: char) { return isLetter(c) || isDigit(c); }

// Les lettres accentuées et non latines sont acceptées dans un nom ; les espaces spéciaux et la
// ponctuation typographique (guillemets courbes...) ne le sont pas.
private method(bool) isLetter(c: char) {
    if (c < '\u{80}') { return (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || c == '_'; }
    return (c >= '\u{C0}' && c < '\u{2000}' && !(c is '×' or '÷' or '\u{37E}'))
        || (c >= '\u{3040}' && c < '\u{E000}');
}
