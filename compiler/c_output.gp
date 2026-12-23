// Le texte C produit, et les littéraux tels que le C les écrit.
import type;

class Output {
    let lines: string[] = [];
    var margin: string = "";

    method write(line: string) { lines.push(margin + line); }
    method indent() { margin += "    "; }
    method unindent() { margin = margin.substring(4); }

    // Oublie tout ce qui suit les `length` premières lignes.
    method shorten(length: int) { while (lines.length > length) { lines.pop(); } }

    method(string) text() { return if (lines.length > 0) lines.join("\n") + "\n" else ""; }
}

// Les octets d'un caractère en UTF-8.
method(int[]) bytesOf(c: char) {
    let code = int(c);
    if (code < 0x80) { return [code]; }
    let last = 0x80 + code % 64;
    if (code < 0x800) { return [0xC0 + code / 64, last]; }
    let middle = 0x80 + code / 64 % 64;
    if (code < 0x10000) { return [0xE0 + code / 4096, middle, last]; }
    return [0xF0 + code / 262144, 0x80 + code / 4096 % 64, middle, last];
}

method(int) byteLength(text: string) {
    var length = 0;
    for (let c in text) {
        let code = int(c);
        length += if (code < 0x80) 1 else if (code < 0x800) 2 else if (code < 0x10000) 3 else 4;
    }
    return length;
}

// Littéral de chaîne C. L'octal sur trois chiffres évite toute ambiguïté.
method(string) quotedC(text: string) {
    var result = "\"";
    for (let c in text) {
        if (c == '\n') { result += "\\n"; }
        else if (c < ' ' || c > '~' || c == '"' || c == '\\' || c == '?') {
            for (let b in bytesOf(c)) { result += "\\${b / 64}${b / 8 % 8}${b % 8}"; }
        } else { result += c; }
    }
    return result + '"';
}

method(string) intText(value: int) {
    if (value == -9223372036854775808) { return "INT64_MIN"; }
    return if (value < 0) "(${value}LL)" else "${value}LL";
}

method(string) decimalText(value: double, type: Type) {
    return match (type.shape) {
        Float => "((float)${value})";
        else => if (value < 0) "(${value})" else "${value}";
    };
}
