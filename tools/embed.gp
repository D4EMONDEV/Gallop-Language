// Transforme un fichier en module Gallop, pour l'intégrer au compilateur : il contient la méthode `nom`, qui renvoie le
// texte du fichier.
//
//   gallop run tools/embed.gp fichier nom > module.gp

method(string) quoted(text: string) {
    let parts = ["\""];
    for (let c in text) {
        parts.push(match (c) {
            '"' => "\\\"";
            '\\' => "\\\\";
            '$' => "\\$";
            '\n' => "\\n";
            else => "${c}";
        });
    }
    parts.push("\"");
    return parts.join("");
}

method(int) main(args: string[]) {
    let text = if (args.length == 2) readFile(args[0]) else null;
    if (text == null) {
        eprintln("Usage : gallop run tools/embed.gp fichier nom");
        return 1;
    }
    println("// Écrit par « make » à partir de ${args[0]} : ne pas modifier.");
    println("method(string) ${args[1]}() { return ${quoted(text)}; }");
    return 0;
}
