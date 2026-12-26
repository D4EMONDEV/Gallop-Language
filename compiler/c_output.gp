// Le texte C produit, et les littéraux tels que le C les écrit.
import type;

let VERSION = "Gallop 0.1.0";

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

// Le nombre d'octets de ce texte en UTF-8.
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
            for (let b in "${c}".toBytes()) { result += "\\${b / 64}${b / 8 % 8}${b % 8}"; }
        } else { result += c; }
    }
    return result + '"';
}

method(string) intText(value: int) {
    if (value == -9223372036854775808) { return "INT64_MIN"; }
    return if (value < 0) "(${value}LL)" else "${value}LL";
}

method(string) decimalText(value: double, type: Type) {
    let text = if (value != value) "NAN" else if (value - value == 0.0) "${value}"
        else if (value > 0) "INFINITY" else "-INFINITY";
    return if (type.shape is Float) "((float)${text})" else if (text.startsWith("-")) "(${text})" else text;
}

test "compte les octets d'un texte" {
    check(byteLength("aé€😀") == 10);
}

test "écrit un texte pour le C" {
    check(quotedC("Bonjour !") == "\"Bonjour !\"");
    check(quotedC("a\nb") == "\"a\\nb\"");
    check(quotedC("\"\\") == "\"\\042\\134\"");
    check(quotedC("??=") == "\"\\077\\077=\"");             // « ??= » serait un trigraphe
    check(quotedC("é1") == "\"\\303\\2511\"");              // le 1 ne fait pas partie du code
}

test "écrit un nombre pour le C" {
    check(intText(42) == "42LL");
    check(intText(-1) == "(-1LL)");
    check(intText(-9223372036854775808) == "INT64_MIN");
    let types = Types();
    check(decimalText(0.5, types.doubleType) == "0.5");
    check(decimalText(-0.5, types.doubleType) == "(-0.5)");
    check(decimalText(2.0, types.floatType) == "((float)2.0)");
    check(decimalText(1.0 / 0.0, types.doubleType) == "INFINITY");
    check(decimalText(-1.0 / 0.0, types.doubleType) == "(-INFINITY)");
}

test "décale et raccourcit le texte produit" {
    let out = Output { };
    check(out.text() == "");
    out.write("if (x) {");
    out.indent();
    out.write("y();");
    out.unindent();
    out.write("}");
    check(out.text() == "if (x) {\n    y();\n}\n");
    out.shorten(1);
    check(out.text() == "if (x) {\n");
}
