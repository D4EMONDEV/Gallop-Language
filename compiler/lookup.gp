// Ce qu'un éditeur affiche sur un nom écrit dans un fichier, et là où il est déclaré.
import analysis;
import ast;
import builtins;
import checker;
import declarations;
import display;
import externs;
import modules;
import names;
import source;
import type;
import typed;

// Ce que désigne le nom situé là, ou null.
method(Thing?) findThing(a: Analysis, offset: int) {
    let i = a.nameAt(offset);
    return if (i != null) a.names().thingAt(i) else null;
}

// Là où cette chose est déclarée ; null si aucun fichier ne la montre.
method(Place?) placeOf(a: Analysis, thing: Thing) {
    let place = declarationOf(thing, a.module());
    return if (place != null && !place.module.isLibrary) place else null;
}

// Ce qu'un éditeur affiche sur un nom : du Gallop, puis des phrases, dont le commentaire de sa déclaration, même dans la
// bibliothèque du langage.
struct Description {
    code: string;
    text: string;
}

method(Description?) describeAt(a: Analysis, offset: int) {
    let i = a.nameAt(offset) ?? return null;
    let thing = a.names().thingAt(i);
    return if (thing != null) describeThing(a, thing) else describeWhole(a, a.module().source.text.substring(a.tokens[i].start, a.tokens[i].span().end()));
}

// int32, uint8... dans le bloc d'une bibliothèque, et non le nom d'un type du programme.
private method(Description?) describeWhole(a: Analysis, name: string) {
    let size = sizeOfWhole(name);
    if (size == null || !a.module().tree.externs.any(e => e.isShared())) { return null; }
    let bits = abs(size) * 8;
    let top = 1 << bits - (if (size < 0) 1 else 0);
    let range = if (bits == 64) "tous les `int` de Gallop" else "de ${if (size < 0) -top else 0} à ${top - 1}";
    let inC = match (name) { "int32" => ", le `int` du C"; "uint32" => ", le `unsigned int` du C"; "uint8" => ", un octet"; "int64" => ", le `long` du C"; else => ""; };
    return Description { code: name, text: "Un nombre de ${bits} bits${inC} : ${range}.\n\nPour le reste du programme, c'est un `int` ordinaire." };
}

method(Description) describeThing(a: Analysis, thing: Thing) {
    let notes: string[] = [];
    match (thing) {
        Method(target) => a.program.signAll([target]);
        Type(symbol) => a.program.signAll(symbol.methods);
        else => {}
    }
    let code = match (thing) {
        Variable(variable, type) => variableText(variable);
        Field(field, _) => fieldText(field);
        Method(target) => methodText(target);
        Type(symbol) => typeText(symbol);
        Case(which, _) => caseText(which);
        Constant(symbol) => constantText(symbol);
        Open(open) => open.name.text;
        Builtin(builtin, type) => usageText(builtin, type);
        File(module) => "import ${importName(a.module(), module) ?? module.name};";
    };
    match (thing) {
        Variable(variable, type) => {
            if (variable.isParam) { notes.push("Paramètre."); }
            if (variable.isCaught) { notes.push("Erreur attrapée."); }
            if (type != variable.type && isNullable(variable.type)) { notes.push("Ici, elle n'est pas null."); }
        }
        Field(_, owner) => notes.push("${if (owner.isEnum()) "Donnée d'un cas" else "Champ"} de `${owner.name()}`.");
        Method(target) => {
            if (target.owner != null) { notes.push("Méthode de `${target.owner!.name()}`."); }
            if (target.host != null) { notes.push("Méthode ajoutée à `${typeName(target.host!)}`."); }
            addHeader(notes, "Fonction", target.decl.header);
        }
        Case(_, owner) => notes.push("Cas de `${owner.name()}`.");
        Constant(symbol) => {
            if (symbol.owner != null) { notes.push("Membre `static` de `${symbol.owner!.name()}`."); }
            addHeader(notes, "Valeur", symbol.decl.header);
        }
        Builtin(builtin, _) => {
            notes.push(builtin.help);
            notes.push("```gallop\n${builtin.example}\n```");
        }
        File(module) => notes.push(module.source.path);
        Open(open) => notes.push("Type à choisir de `${open.owner}`.");
        Type(symbol) => addHeader(notes, "Type", symbol.decl.header);
    }
    let place = match (thing) { File, Open => null; else => declarationOf(thing, a.module()); };
    if (place != null) {
        let comment = commentOf(place.module.source.text, place.span.start);
        if (comment != "") { notes.push(comment); }
    }
    return Description { code: code, text: notes.join("\n\n") };
}

private method addHeader(notes: string[], what: string, header: Extern?) {
    if (header != null && header.isFound) { notes.push("${what} du C, dont `${header.file.text}` donne l'adresse."); }
    else if (header != null && header.isShared()) { notes.push("${what} de la bibliothèque `${header.file.text}`" + (if (let o = header.other) ", ou `${o.text}` sous ${if (isDll(o.text)) "Windows" else "Linux"}." else ".")); }
    else if (header != null) { notes.push("${what} du C, annoncée par `${header.file.text}`.".replace("Type du C, annoncée", "Type du C, annoncé")); }
}

method(string) variableText(variable: Variable) {
    if (variable.isParam || variable.isCaught) { return "${variable.name}: ${typeName(variable.type)}"; }
    let word = if (variable.isVar) "var" else "let";
    return "${if (variable.isWeak) "weak " else ""}${word} ${variable.name}: ${typeName(variable.type)}";
}

method(string) fieldText(field: FieldSymbol) {
    let decl = field.decl;
    let json = decl.json;       // prenom: string as "first-name"
    return "${wordsOf(decl.isPrivate, decl.isProtected)}${bindingText(decl.binding)} ${decl.name.text}: ${typeName(field.type)}"
        + (if (json != null) " as ${quoted(json.text)}" else "");
}

method(string) constantText(symbol: ConstantSymbol) {
    let decl = symbol.decl;
    let words = wordsOf(decl.isPrivate, decl.isProtected) + (if (symbol.owner != null) "static " else "");
    let value = if (decl.header != null) null else shortText(symbol.module.source.text, decl.value.span);
    return "${words}${bindingText(decl.binding)} ${decl.name.text}: ${typeName(symbol.type)}"
        + (if (value != null) " = ${value}" else "");
}

method(string) methodText(m: MethodSymbol) {
    let decl = m.decl;
    if (decl.isTest) { return "test \"${decl.name.text}\""; }
    if (decl.isConstructor) {
        let header = headerOf(m);   // method(Joueur) Joueur(nom: string)
        let name = decl.name.text;
        return wordsOf(decl.isPrivate, decl.isProtected) + "constructor" + header.substring(header.indexOf("${name}(")! + name.length);
    }
    return wordsOf(decl.isPrivate, decl.isProtected) + (if (decl.isStatic) "static " else if (decl.isAbstract) "abstract " else "")
        + headerOf(m);
}

private method(string) wordsOf(isPrivate: bool, isProtected: bool) {
    return if (isPrivate) "private " else if (isProtected) "protected " else "";
}

private let MAX_SHOWN = 12;     // champs ou cas montrés au plus

method(string) typeText(s: TypeSymbol) {
    if (s.isForeign()) { return "class ${s.name()};"; }
    let word = (if (s.decl.isAbstract) "abstract " else "") + kindText(s.decl.kind);
    let extended = if (s.parent != null) " extends ${typeName(s.parent!.type)}" else "";
    let implemented = if (s.interfaces.length > 0) " implements ${s.interfaces.map(i => typeName(i.type)).join(", ")}" else "";
    let lines = if (s.isEnum()) s.cases.map(c => "${caseText(c)},")
        else if (s.isInterface()) s.methods.map(m => "${headerOf(m)};")
        else s.ownFields().filter(f => !f.decl.isPrivate).map(f => "${fieldText(f)};");
    if (lines.length > MAX_SHOWN) {
        while (lines.length >= MAX_SHOWN) { lines.pop(); }
        lines.push("...");
    }
    let body = if (lines.length > 0) "{\n${lines.map(l => "    ${l}\n").join("")}}" else "{ }";
    let types = if (s.args.length > 0) "<${s.args.map(t => typeName(t)).join(", ")}>" else "";
    return "${word} ${s.name()}${types}${extended}${implemented} ${body}";
}

// T et K remplacés par les types de cet objet.
method(string) usageText(builtin: Builtin, type: Type?) {
    if (type == null) { return builtin.usage; }
    return match (underlying(type).shape) {
        List(element) => builtin.usage.replace("T", typeName(element));
        Fixed(element, _) => builtin.usage.replace("T", typeName(element));
        Map(value, key) => builtin.usage.replace("K", typeName(key)).replace("T", typeName(value));
        else => builtin.usage;
    };
}

// Ce texte du programme, s'il est court.
private method(string?) shortText(text: string, span: Span) {
    if (span.length > 60) { return null; }
    let found = text.substring(span.start, span.end());
    return if (found.contains('\n')) null else found;
}

// Le commentaire qui accompagne ce qui est déclaré là : les lignes juste au-dessus, puis la fin de la même ligne.
method(string) commentOf(text: string, at: int) {
    var lineStart = startOfLine(text, at);
    let lines: string[] = [];
    while (lineStart > 0) {
        let before = startOfLine(text, lineStart - 1);
        let line = text.substring(before, lineStart - 1).trim();
        if (!line.startsWith("//") || line.contains("---")) { break; }  // // --- Titre ---
        lines.push(line.substring(2).trim());
        lineStart = before;
    }
    lines.reverse();

    var last = ' ';     // le dernier caractère qui n'est pas un espace
    for (var i = at; i + 1 < text.length && text[i] != '\n'; i++) {
        let isEnd = last is ';' or ',' or '{' or '}';
        if (text[i] == '/' && text[i + 1] == '/' && isEnd) {
            lines.push(text.substring(i + 2, endOfLine(text, i)).trim());
            break;
        }
        if (text[i] != ' ') { last = text[i]; }
    }
    return lines.join("\n");
}

private method(int) startOfLine(text: string, at: int) {
    var start = at;
    while (start > 0 && text[start - 1] != '\n') { start--; }
    return start;
}

private method(int) endOfLine(text: string, at: int) {
    var end = at;
    while (end < text.length && text[end] != '\n' && text[end] != '\r') { end++; }
    return end;
}

test "trouve le commentaire d'une déclaration" {
    let text = "// --- Titre ---\n\n// Une phrase.\n// Une autre.\nlet a = 1; // la fin\nlet b = \"http://x\";\n";
    check(commentOf(text, text.indexOf("a = 1")!) == "Une phrase.\nUne autre.\nla fin");
    check(commentOf(text, text.indexOf("b =")!) == "");
    check(commentOf(text, 0) == "");
}

private let SAMPLE = """
    // Quelqu'un qui joue.
    class Joueur {
        let nom: string;
        var score: int = 0;     // jamais négatif
        method ajoute(points: int) { score += points; }
    }
    enum Forme { Vide, Rond(rayon: double) }
    let DEPART = 10;
    method(double) aire(f: Forme) { return match (f) { Rond(r) => r * r * PI; Vide => 0.0; }; }
    method main() {
        let j = Joueur { nom: "Zoé", score: DEPART };
        j.ajoute(5);
        let mots = [j.nom].map(x => x.length);
        let rien: Joueur? = null;
        println("\${rien?.nom ?? "personne"} \${aire(Forme.Rond(1.5))}");
        if (rien != null) { rien.ajoute(mots[0]); }
        for (let i, m in mots) { mots.push(i + m); }
    }
    """;

// Ce que l'éditeur montre sur le nom qui suit ce repère.
private method(string) shownAt(text: string, mark: string) {
    let a = analyseFile("jeu.gp", text, [], null);
    let at = text.indexOf(mark)! + mark.length;
    let description = describeAt(a, at) ?? return "rien";
    let thing = findThing(a, at);
    let place = if (thing != null) placeOf(a, thing) else null;
    return "${description.code} | ${description.text.replace("\n", " ")} | ${place?.span?.start ?? -1}";
}

test "dit ce que désigne un type à choisir" {
    let text = """
        class Boite<T> implements Vue<T> { let x: T; method(Boite<U>) change<U>(f: (T) => U) { let y: U = f(x); return Boite { x: y }; } }
        interface Vue<T> { }
        method(T) meme<T>(x: T) { return x; }
        method main() { println(meme(Boite { x: 1 }.change(n => "a").x)); }

        """;
    let at = (mark: string) => shownAt(text, mark);
    check(at("class Boite<").startsWith("T | Type à choisir de `Boite<T>`."));
    check(at("implements Vue<").startsWith("T | Type à choisir de `Boite<T>`."));
    check(at("let x: ").startsWith("T | Type à choisir de `Boite<T>`."));
    check(at("method(Boite<").startsWith("U | Type à choisir de `change`."));
    check(at("let y: ").startsWith("U | Type à choisir de `change`."));
    check(at("interface Vue<").startsWith("T | Type à choisir de `Vue<T>`."));
    check(at("method(").startsWith("Boite") == false || at("method(").contains("class Boite<T>"));
    check(at("meme<").startsWith("T | Type à choisir de `meme`."));
    check(at("println(").startsWith("method(int) meme<int>(x: int)") || at("println(").startsWith("method(string) meme<string>"));
    check(at("{ x: 1 }.").startsWith("method(Boite<string>) change<string>(f: (int) => string)"));
}

test "dit ce qui vient du C" {
    let text = """
        extern "math.h" link "m" {
            // Le rapport d'un cercle.
            let M_PI: double;
            method(double) cbrt(x: double);
            class Trou;
        }
        method main() { println(cbrt(M_PI)); let t: Trou? = null; }

        """;
    let at = (mark: string) => shownAt(text, mark);
    check(at("println(").startsWith("method(double) cbrt(x: double)"));
    check(at("println(").contains("Fonction du C, annoncée par `math.h`."));
    check(at("cbrt(M").startsWith("let M_PI: double"));
    check(at("cbrt(M").contains("Le rapport d'un cercle."));
    check(at("let t: ").startsWith("class Trou"));
    check(at("method(double) ") == at("println("));
}

test "dit ce qui vient d'une bibliothèque" {
    let text = """
        extern "libm.so.6" { method(double) ldexp(x: double, n: int32); method(uint8) f(); method(int64) lround(x: double); }
        method main() { println(ldexp(8.0, 2)); }

        """;
    check(shownAt(text, "println(").contains("Fonction de la bibliothèque `libm.so.6`."));
    check(shownAt(text, "n: ").startsWith("int32 | Un nombre de 32 bits, le `int` du C : de -2147483648 à 2147483647."));
    check(shownAt(text, "; method(").startsWith("uint8 | Un nombre de 8 bits, un octet : de 0 à 255."));
    check(shownAt(text, "f(); method(").startsWith("int64 | Un nombre de 64 bits, le `long` du C : tous les `int` de Gallop."));
    check(shownAt("method f(n: int32) { }", "n: ") == "rien");
    let found = "extern find { method(int32) abs(n: int32); }\nmethod(int) find(name: string) { return 0; }\nmethod main() { println(abs(2)); }\n";
    check(shownAt(found, "println(").contains("Fonction du C, dont `find` donne l'adresse."));
    check(shownAt(found, "extern ").startsWith("method(int) find(name: string)"));
}

test "dit ce que désigne chaque nom" {
    let at = (mark: string) => {
        let parts = shownAt(SAMPLE, mark).split(" | ");
        return "${parts[0]} | ${parts[1]}";
    };
    check(at("class ").startsWith("class Joueur {\n    let nom: string;\n    var score: int;\n} | Quelqu'un qui joue."));
    check(at("int) { ") == "var score: int | Champ de `Joueur`.  jamais négatif");
    check(at("score += ") == "points: int | Paramètre.");
    check(at("aire(f: ").startsWith("enum Forme {\n    Vide,\n    Rond(rayon: double),\n} | "));
    check(at("{ return match (f) { ") == "Rond(rayon: double) | Cas de `Forme`.");
    check(at("=> ") == "let r: double | ");
    check(at("score: D") == "let DEPART: int = 10 | ");
    check(at("Joueur { ") == "let nom: string | Champ de `Joueur`.");
    check(at("j.") == "method ajoute(points: int) | Méthode de `Joueur`.");
    check(at("[j.nom].").startsWith("method(valeur[]) map(calcul: (string) => valeur) | "));
    check(at("map(x => x.").startsWith("length: int | Le nombre de caractères."));
    check(at("\${rien?.") == "let nom: string | Champ de `Joueur`.");
    check(at("{ rien") == "let rien: Joueur? | Ici, elle n'est pas null.");
    check(at("mots.push(i + ") == "let m: int | ");
    check(at("Forme.") == "Rond(rayon: double) | Cas de `Forme`.");
    check(shownAt(SAMPLE, "let j ") == "rien");
}

test "dit ce que désigne un nom dans une méthode ajoutée" {
    let text = """
        // Un endroit.
        class Lieu<T> { let nom: T; static let MAX = 3; }
        // En toutes lettres.
        method(string) DateTime.enLettres(mot: string) { return "\${day} \${mot} \${this.year} \${addDays(1).month} \${autre()}"; }
        method(int) DateTime.autre() { return 1; }
        method(T) Lieu<T>.lequel<T>() { let n = MAX; return nom; }
        method(bool) string.estVide() { return length == 0 || trim() == "" || all(c => c == ' '); }
        method main() {
            println(now().enLettres("x"));
            println(Lieu { nom: 'a' }.lequel());
            let f = "".estVide;
            if (let lieu = "12".toInt()) { println(lieu); }
            println((Lieu { nom: 2 } with { nom: 5 }).nom);
        }

        """;
    let at = (mark: string) => shownAt(text, mark);
    check(at("now().").startsWith("method(string) DateTime.enLettres(mot: string) | Méthode ajoutée à `DateTime`.  En toutes lettres. | "));
    check(at("method(string) DateTime.") == at("now()."));
    check(at("return \"\${").startsWith("var day: int | Champ de `DateTime`."));
    check(at("this.").contains("year: int | Champ de `DateTime`"));
    check(at("this.year} \${").startsWith("method(DateTime) addDays("));
    check(at("month} \${").startsWith("method(int) DateTime.autre() | "));
    check(at("method(T) ").startsWith("class Lieu<T>"));
    check(at("method(T) Lieu<").startsWith("T | Type à choisir de `lequel`."));
    check(at("let n = ").startsWith("static let MAX: int = 3 | "));
    check(at("return nom").contains("nom: T | Champ de `Lieu"));
    check(at("'a' }.").startsWith("method(char) Lieu<char>.lequel<char>() | "));
    check(at("estVide() { return ").startsWith("length: int | Le nombre de caractères."));
    check(at("== 0 || ").startsWith("method(string) trim() | "));
    check(at("let f = \"\".").startsWith("method(bool) string.estVide() | "));
    check(at("if (let ").startsWith("let lieu: int | ") && at("{ println(").startsWith("let lieu: int | "));
    check(at("with { ").startsWith("let nom: int | Champ de `Lieu"));

    let ranges = "method f(r: int..) { println(r.length); println(r.last()); for (let i in r) { println(i); } let t = r.map(x => x * 2); }";
    check(shownAt(ranges, "f(r: ").contains("} | Une suite de nombres, comme 0..9 ou 100..0 by -10."));
    check(shownAt(ranges, "f(").startsWith("r: int.."));
    check(shownAt(ranges, "r.").startsWith("let length: int | Champ de `int..`."));
    check(shownAt(ranges, "println(r.last()); for (let ").startsWith("let i: int"));

    // Près d'une erreur, l'arbre du programme ne dit plus tout.
    let broken = text.replace("return 1;", "return absent + day;").replace("now().enL", "absent().enL");
    check(shownAt(broken, "absent().").startsWith("method(string) DateTime.enLettres("));
    check(shownAt(broken, "absent + ").contains("day: int | "));
}

test "dit ce qui vient de la bibliothèque, et le nom d'un champ en JSON" {
    let text = """
        class Joueur { let prenom: string as "first-name"; }
        method main() { let j = fromJson<Joueur>("{}"); println(parseJson(j.prenom)); }

        """;
    let at = (mark: string) => shownAt(text, mark);
    check(at("class Joueur { let ").startsWith("let prenom: string as \"first-name\" | Champ de `Joueur`."));
    check(at("println(").startsWith("method(Json) parseJson(text: string) | "));
    check(at("println(").length > "method(Json) parseJson(text: string) | ".length);
}

test "dit ce que désigne un nom venu de la classe parente" {
    let text = """
        // Tout ce qui vit.
        abstract class Bete<T> {
            protected let nom: T;
            constructor(nom: T) { this.nom = nom; }
            abstract method(T) cri();
            protected static var total: int = 0;
            static let PATTES: int = 4;
            private static let SECRET: int = 1;
        }
        class Chien extends Bete<string> {
            static let DEUX: int = PATTES * 2;
            static let RATE: int = SECRET;
            constructor(nom: string) { super(nom); total++; }
            override method(string) cri() { return nom; }
            protected method(string) deux() { return super.toString() + cri(); }
        }
        method main() { println(Chien("Rex").cri()); }

        """;
    let at = (mark: string) => shownAt(text, mark);
    check(at("class Chien extends ").startsWith("abstract class Bete<T> {\n    protected let nom: T;\n} | Tout ce qui vit."));
    check(at("protected method(string) ").startsWith("protected method(string) deux() | Méthode de `Chien`."));
    check(at("abstract method(T) ").startsWith("abstract method(T) cri() | Méthode de `Bete"));
    check(at("super(nom); ").startsWith("protected static var total: int = 0 | "));
    check(at("cri() { return ").startsWith("protected let nom: string | Champ de `Bete"));
    check(at("println(").startsWith("constructor(nom: string) | "));
    check(at("DEUX: int = ").startsWith("static let PATTES: int = 4 | "));
    check(at("RATE: int = ") == "rien");
}
