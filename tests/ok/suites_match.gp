// Une suite dans un cas de « match ».
let PETIT = 9;
let LETTRE = 'm';
class Note { static let BIEN = 10; }

method(string) mention(n: int) {
    return match (n) {
        0..PETIT => "insuffisant";
        Note.BIEN..<16 => "bien";
        16..20 => "très bien";
        -5..-1, 21 => "presque une note";
        else => "impossible";
    };
}

method(string) genre(c: char) {
    return match (c) {
        'a'..<LETTRE, 'A'..<'M' => "début";
        LETTRE..'z', 'M'..'Z' => "fin";
        '0'..'9' => "chiffre";
        'é', '\u{4E00}'..'\u{9FFF}' => "autre écriture";
        else => "signe";
    };
}

method(string) peut(n: int?) {
    match (n) {
        null => return "rien";
        1..3 => return "1 à 3";
        -9223372036854775808..0 => return "négatif";
        4..9223372036854775807 => return "grand";
        else => return "jamais";
    }
}

// null n'est pas 0, même quand la suite qui contient 0 vient d'abord.
method(string) zero(n: int?) { return match (n) { -1..3 => "petit"; null => "rien"; else => "autre"; }; }
method(string) code(c: char?) { return match (c) { '\0'..'z' => "ascii"; null => "rien"; else => "autre"; }; }

method main() {
    for (let n in [-6, -5, -1, 0, 9, 10, 15, 16, 20, 21, 22]) { printf("${n} ${mention(n)}, "); }
    println("");
    for (let c in "alAL mzMZ059é日!") { printf("${c} ${genre(c)}, "); }
    println("");
    let min: int? = -9223372036854775808;
    for (let n in [null, 1, 3, 0, min, 4, 9223372036854775807]) { printf("${peut(n)}, "); }
    println("");
    println("${zero(null)} ${zero(0)} ${zero(4)} ${code(null)} ${code('a')} ${code('é')}");
}
