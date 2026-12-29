// Ce que l'on écrit par habitude, et comment Gallop le dit. Chaque texte se met à la fin d'un message ; il est vide si ce nom n'en évoque aucun.

// Une valeur : self.nom, None, console.log(...)
method(string) valueHabit(name: string) {
    return match (name) {
        "self", "Self", "me" => "\nSolution : l'objet de la méthode s'appelle « this ».";
        "None", "nil", "NULL", "Null", "nullptr", "undefined" => "\nSolution : écris « null ».";
        "True", "TRUE" => "\nSolution : écris « true ».";
        "False", "FALSE" => "\nSolution : écris « false ».";
        "console", "System", "Console", "stdout", "out" => "\nSolution : pour afficher une valeur, écris « println(valeur) ».";
        "stdin" => "\nSolution : pour lire une ligne, écris « readLine() ».";
        else => "";
    };
}

// Une méthode que l'on appelle seule : print(x), len(t)
method(string) callHabit(name: string) {
    return match (name) {
        "print", "puts", "echo", "printLine", "writeLine", "WriteLine", "Println", "Print" => "\nSolution : écris « println(valeur) », ou « printf(valeur) » pour rester sur la même ligne.";
        "str", "toString", "String" => "\nSolution : écris « string(valeur) », ou mets-la dans un texte, « \"\${valeur}\" ».";
        "len", "length", "size", "count", "strlen", "sizeof" => "\nSolution : écris « t.length ».";
        "input", "prompt", "scanf", "gets", "readln", "readline" => "\nSolution : écris « readLine(\"Ton nom ? \") ».";
        "range" => "\nSolution : écris « 0..<10 », comme dans « for (let i in 0..<10) ».";
        "parseInt", "atoi", "toInt" => "\nSolution : écris « texte.toInt() ».";
        "parseFloat", "parseDouble", "atof", "toDouble", "float64" => "\nSolution : écris « texte.toDouble() ».";
        "rand", "randint", "randrange", "randomInt" => "\nSolution : écris « random(1..6) ».";
        "assert" => "\nSolution : dans un test, écris « check(condition) ».";
        "not" => "\nSolution : écris « !(condition) ».";
        "sorted" => "\nSolution : écris « t.sort() », qui range le tableau lui-même.";
        else => "";
    };
}

// Une méthode ou un champ d'un tableau, d'un texte ou d'un dictionnaire : t.size(), t.forEach(...)
method(string) memberHabit(name: string) {
    return match (name) {
        "length", "size", "count", "len", "Length", "Count", "getLength" => "\nSolution : écris « length », sans parenthèses.";
        "forEach", "foreach", "each" => "\nSolution : écris « for (let x in t) { ... } ».";
        "isEmpty", "empty" => "\nSolution : écris « t.length == 0 ».";
        "includes", "has", "contain", "containsKey", "has_key", "hasKey", "exists" => "\nSolution : utilise « contains(...) ».";
        "sorted" => "\nSolution : utilise « sort() », qui range le tableau lui-même.";
        "reversed" => "\nSolution : utilise « reverse() », qui retourne le tableau lui-même.";
        "charAt", "at", "get_at" => "\nSolution : écris « [place] », comme « t[0] ».";
        "strip", "chomp" => "\nSolution : utilise « trim() ».";
        "substr", "sub", "mid" => "\nSolution : utilise « substring(début, fin) ».";
        "reduce", "fold" => "\nSolution : écris une boucle, « for (let x in t) { ... } », ou « sum() » pour une somme.";
        else => "";
    };
}

// Un type : List<int>, String, boolean
method(string) typeHabit(name: string) {
    let known = match (name) {
        "String", "str", "Str" => "string";
        "Integer", "Int", "i32", "i64", "long", "Long", "short", "integer", "usize", "size_t" => "int";
        "Float", "Double", "f64", "number", "Number", "decimal", "real" => "double";
        "f32" => "float";
        "boolean", "Boolean", "Bool" => "bool";
        "Char", "Character", "rune" => "char";
        "Void", "None", "Unit" => "void";
        else => "";
    };
    if (known != "") { return "\nSolution : écris « ${known} »."; }
    return match (name) {
        "List", "Array", "ArrayList", "Vec", "Vector", "vector", "list", "array", "Seq" => "\nSolution : un tableau d'int s'écrit « int[] ».";
        "Map", "HashMap", "Dictionary", "Dict", "dict", "map", "Record" => "\nSolution : un dictionnaire qui range des int par texte s'écrit « int[string] ».";
        "Optional", "Option", "Maybe" => "\nSolution : un int qui peut manquer s'écrit « int? ».";
        "Object", "object", "Any", "any", "dynamic", "var", "auto" => "\nPourquoi : chaque valeur a un type précis.\nSolution : écris-le, ou une interface pour en accepter plusieurs.";
        "Exception", "Error" => "\nSolution : déclare la tienne, « exception Erreur { message: string; } ».";
        else => "";
    };
}

// Ce par quoi commence une instruction : elif (...), switch (...)
method(string?) statementHabit(word: string) {
    return match (word) {
        "elif", "elsif", "elseif", "elseIf" => "écris « else if (condition) { ... } »";
        "switch", "case", "when" => "écris « match (valeur) { 1 => ...; 2 => ...; else => ...; } »";
        "foreach", "forEach" => "écris « for (let x in t) { ... } »";
        "do", "loop", "repeat" => "écris « while (true) { ... } », avec un « break; » pour en sortir";
        "until", "unless" => "écris « while (!condition) { ... } », ou « if (!condition) { ... } »";
        "except", "rescue" => "écris « catch (e) { ... } »";
        "raise" => "écris « throw Erreur { ... }; »";
        "pass" => "un bloc vide s'écrit « { } »";
        "using", "defer" => "ce qui se ferme tout seul s'écrit dans un « destructor », le reste dans « finally { ... } »";
        else => null;
    };
}

// Le mot qui déclare une méthode ailleurs.
method(bool) isMethodWord(word: string) { return word is "function" or "func" or "fun" or "fn" or "def" or "sub" or "proc" or "procedure"; }
// Celui d'une variable, ou d'une constante.
method(bool) isLetWord(word: string) { return word is "const" or "final" or "val" or "auto" or "dim" or "local" or "mut" or "define"; }

test "ne dit rien d'un nom ordinaire" {
    for (let name in ["nom", "joueur", "total"]) {
        check(valueHabit(name) + callHabit(name) + memberHabit(name) + typeHabit(name) == "");
        check(statementHabit(name) == null);
    }
}
