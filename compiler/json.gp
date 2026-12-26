// Le JSON, format des messages que s'échangent un éditeur et « gallop lsp ».

enum Json {
    Null, Bool(value: bool), Number(value: double), Text(value: string), List(items: Json[]), Object(fields: Json[string])

    // Ce que contient cette valeur ; null si elle est d'une autre sorte.
    method(string?) text() { return if (this is Text(value)) value else null; }
    method(int?) number() { return if (this is Number(value)) int(value) else null; }
    method(Json[]) items() { return if (this is List(items)) items else []; }

    // objet.nom ; Null si ce n'est pas un objet, ou s'il n'a pas ce champ.
    method(Json) get(name: string) {
        return if (this is Object(fields)) fields[name] ?? Json.Null else Json.Null;
    }

    method(bool) isNull() { return this is Null; }
    method(bool) isTrue() { return this is Bool(value) && value; }
}

method(Json) jsonOf(number: int) { return Json.Number(double(number)); }

// --- Écriture -----------------------------------------------------------------------

// Seulement des caractères ASCII : la longueur du texte est ainsi son nombre d'octets, qu'il faut annoncer.
method(string) writeJson(value: Json) {
    let parts: string[] = [];
    addJson(value, parts);
    return parts.join("");
}

private method addJson(value: Json, parts: string[]) {
    match (value) {
        Null => parts.push("null");
        Bool(b) => parts.push("${b}");
        Number(n) => parts.push(if (n == floor(n) && abs(n) < 1000000000000000.0) "${int(n)}" else "${n}");
        Text(text) => addText(text, parts);
        List(items) => {
            parts.push("[");
            for (let i, item in items) {
                if (i > 0) { parts.push(","); }
                addJson(item, parts);
            }
            parts.push("]");
        }
        Object(fields) => {
            parts.push("{");
            var isFirst = true;
            for (let name, item in fields) {
                if (!isFirst) { parts.push(","); }
                isFirst = false;
                addText(name, parts);
                parts.push(":");
                addJson(item, parts);
            }
            parts.push("}");
        }
    }
}

private method addText(text: string, parts: string[]) {
    parts.push("\"");
    var start = 0;  // ce qui suit s'écrit tel quel
    var i = 0;
    for (let c in text) {
        if (c < ' ' || c > '~' || c == '"' || c == '\\') {
            if (i > start) { parts.push(text.substring(start, i)); }
            start = i + 1;
            parts.push(escaped(c));
        }
        i++;
    }
    if (i > start) { parts.push(if (start == 0) text else text.substring(start)); }
    parts.push("\"");
}

private method(string) escaped(c: char) {
    return match (c) {
        '"' => "\\\"";
        '\\' => "\\\\";
        '\n' => "\\n";
        '\r' => "\\r";
        '\t' => "\\t";
        else => unitsOf(int(c)).map(u => "\\u${u.toHex(4)}").join("");
    };
}

// JSON compte en unités de 16 bits : un caractère de code plus grand s'écrit en deux morceaux.
private let WIDE = 65536;           // le premier de ces caractères
private let HIGH = 55296;           // premier morceau, à partir de D800
private let LOW = 56320;            // second morceau, à partir de DC00
private let HALF = 1024;

private method(int[]) unitsOf(code: int) {
    return if (code < WIDE) [code] else [HIGH + (code - WIDE) / HALF, LOW + (code - WIDE) % HALF];
}

// --- Lecture ------------------------------------------------------------------------

private let MAX_DEPTH = 200;    // imbrication maximale, protège la pile

// La valeur que ce texte décrit ; null s'il est mal formé.
method(Json?) parseJson(text: string) {
    let reader = JsonReader { text: text };
    let value = reader.read(0);
    reader.skipBlanks();
    return if (reader.isBroken || reader.pos < text.length) null else value;
}

private class JsonReader {
    let text: string;
    var pos: int = 0;
    var isBroken: bool = false;

    method(char) peek() { return if (pos < text.length) text[pos] else '\0'; }

    method skipBlanks() {
        while (peek() == ' ' || peek() == '\n' || peek() == '\r' || peek() == '\t') { pos++; }
    }

    // Lit ce mot ou ce signe s'il vient maintenant.
    method(bool) accept(word: string) {
        if (pos + word.length > text.length || text.substring(pos, pos + word.length) != word) { return false; }
        pos += word.length;
        return true;
    }

    method(Json) fail() {
        isBroken = true;
        return Json.Null;
    }

    method(Json) read(depth: int) {
        skipBlanks();
        if (depth > MAX_DEPTH) { return fail(); }
        return match (peek()) {
            '{' => readObject(depth);
            '[' => readList(depth);
            '"' => Json.Text(readText());
            't' => if (accept("true")) Json.Bool(true) else fail();
            'f' => if (accept("false")) Json.Bool(false) else fail();
            'n' => if (accept("null")) Json.Null else fail();
            else => readNumber();
        };
    }

    method(Json) readList(depth: int) {
        let items: Json[] = [];
        pos++;
        skipBlanks();
        if (accept("]")) { return Json.List(items); }
        while (!isBroken) {
            items.push(read(depth + 1));
            skipBlanks();
            if (accept("]")) { break; }
            if (!accept(",")) { return fail(); }
        }
        return Json.List(items);
    }

    method(Json) readObject(depth: int) {
        let fields: Json[string] = [];
        pos++;
        skipBlanks();
        if (accept("}")) { return Json.Object(fields); }
        while (!isBroken) {
            skipBlanks();
            if (peek() != '"') { return fail(); }
            let name = readText();
            skipBlanks();
            if (!accept(":")) { return fail(); }
            fields[name] = read(depth + 1);
            skipBlanks();
            if (accept("}")) { break; }
            if (!accept(",")) { return fail(); }
        }
        return Json.Object(fields);
    }

    method(Json) readNumber() {
        let start = pos;
        while (isInNumber(peek())) { pos++; }
        let value = text.substring(start, pos).toDouble();
        return if (value != null) Json.Number(value) else fail();
    }

    // Le contenu d'un texte, pris par morceaux entre deux « \ ».
    method(string) readText() {
        let parts: string[] = [];
        pos++;
        var start = pos;
        while (peek() != '"') {
            if (peek() < ' ') { // une fin de ligne s'écrit \n ; la fin du message est aussi une erreur
                isBroken = true;
                return "";
            }
            if (peek() != '\\') { pos++; continue; }
            parts.push(text.substring(start, pos));
            pos++;
            parts.push("${readEscape()}");
            start = pos;
        }
        parts.push(text.substring(start, pos));
        pos++;
        return parts.join("");
    }

    method(char) readEscape() {
        let c = peek();
        pos++;
        return match (c) {
            'n' => '\n';
            'r' => '\r';
            't' => '\t';
            'b' => '\u{8}';
            'f' => '\u{C}';
            'u' => readUnicode();
            '"', '\\', '/' => c;
            else => unknown();
        };
    }

    method(char) unknown() {
        isBroken = true;
        return '\u{FFFD}';
    }

    // Ce qui suit « \u ». Un morceau qui n'a pas sa moitié ne désigne aucun caractère.
    method(char) readUnicode() {
        let first = readHex();
        if (first < HIGH || first >= LOW + HALF) { return char(first); }
        if (first >= LOW || !accept("\\u")) { return '\u{FFFD}'; }
        let second = readHex();
        if (second < LOW || second >= LOW + HALF) { return '\u{FFFD}'; }
        return char(WIDE + (first - HIGH) * HALF + second - LOW);
    }

    method(int) readHex() {
        var value = 0;
        for (let i in 1..4) {
            let c = peek();
            let digit = match (c) {
                '0'..'9' => int(c) - int('0');
                'a'..'f' => int(c) - int('a') + 10;
                'A'..'F' => int(c) - int('A') + 10;
                else => -1;
            };
            if (digit < 0) { isBroken = true; return 0; }
            value = value * 16 + digit;
            pos++;
        }
        return value;
    }
}

private method(bool) isInNumber(c: char) {
    return c >= '0' && c <= '9' || c == '-' || c == '+' || c == '.' || c == 'e' || c == 'E';
}

test "écrit et relit du JSON" {
    let text = "{\"id\":1,\"liste\":[true,null,-2.5,[],{}],\"nom\":\"dit \\\"oui\\\"\\n\"}";
    let value = parseJson(text)!;
    check(writeJson(value) == text);
    check(value.get("id").number()! == 1);
    check(value.get("liste").items().length == 5);
    check(value.get("nom").text()! == "dit \"oui\"\n");
    check(value.get("absent").isNull());
    check(value.get("id").get("x").isNull());
}

test "n'écrit que des caractères ASCII" {
    let text = "é€字😀\u{1}/";
    let written = writeJson(Json.Text(text));
    check(written == "\"\\u00e9\\u20ac\\u5b57\\ud83d\\ude00\\u0001/\"");
    check(parseJson(written)!.text()! == text);
    check(parseJson("\"é\\/\\b\\f\"")!.text()! == "é/\u{8}\u{C}");
    check(parseJson("\"\\ud83dx\\ude00\"")!.text()! == "\u{FFFD}x\u{FFFD}");
}

test "refuse un JSON mal formé" {
    let texts = ["", "[1,]", "[1", "{\"a\" 1}", "{a:1}", "\"a", "\"a\n\"", "\"\\x\"", "\"\\u12g4\"", "tru", "1 2", "-", "[1}"];
    for (let text in texts) {
        check(parseJson(text) == null);
    }
    var deep = "";
    for (let i in 1..100000) { deep += '['; }
    check(parseJson(deep) == null);
}
