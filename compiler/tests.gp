// Les tests des étapes enchaînées : un petit programme traverse le lexer, le parser et la vérification des types, puis
// devient un exécutable. Ceux d'une seule méthode sont à côté d'elle, dans son fichier.
// Ce fichier importe gallop.gp : « gallop test compiler/tests.gp » lance donc tous les tests du compilateur.
import ast;
import checker;
import declarations;
import gallop;
import lexer;
import m_program;
import modules;
import parser;
import project;
import source;
import target;
import token;
import type;
import typed;

private method(Source) sourceOf(text: string) {
    let source = Source { path: "jeu.gp", text: text };
    source.report.colored = false;
    return source;
}

// Les messages, chacun sur une ligne et précédé de l'endroit qu'il montre : 2:5 Il manque un type ici.
private method(string[]) messagesOf(report: Report) { return report.messages.map(textOf); }

private method(string) textOf(m: Message) {
    let place = m.place().split(':');
    return "${place[1]}:${place[2]} ${m.text.replace("\n", " ")}";
}

private method(Module[]) loaded(source: Source) { return Loader(source, plainProject(folderOf(source.path), source.report), [], false).run(); }

// --- Lexer --------------------------------------------------------------------------

private method(Token[]) lex(text: string) { return Lexer(sourceOf(text)).run(); }
private method(string) kindsOf(text: string) { return "${lex(text).map(t => t.kind)}"; }

private method(string[]) lexErrors(text: string) {
    let source = sourceOf(text);
    Lexer(source).run();
    return messagesOf(source.report);
}

test "découpe une déclaration" {
    let tokens = lex("let x = 12; // fin");
    check("${tokens.map(t => t.kind)}" == "[Let, Name, Assign, Integer, Semicolon, End]");
    check(tokens[1].text == "x");
    check(tokens[1].span() == Span { start: 4, length: 1 });
    check(tokens[3].integer == 12);
}

test "prend toujours le symbole le plus long" {
    check(kindsOf("a ??= b ?? c?.d") == "[Name, OtherwiseAssign, Name, Otherwise, Name, QuestionDot, Name, End]");
    check(kindsOf("0..<9") == "[Integer, Until, Integer, End]");
    check(kindsOf("1..9") == "[Integer, To, Integer, End]");
    check(kindsOf("x=>=y") == "[Name, Arrow, Assign, Name, End]");
    check(kindsOf("a <<= b << c <= d") == "[Name, ShiftLeftAssign, Name, ShiftLeft, Name, LessEqual, Name, End]");
    check(kindsOf("a >>> b") == "[Name, Greater, Greater, Greater, Name, End]");    // le parser les réunit : Pile<Pile<int>>
}

test "lit les nombres et les caractères" {
    check(lex("1_000_000")[0].integer == 1000000);
    check(lex("0xFF")[0].integer == 255);
    check(lex("2.5")[0].decimal == 2.5);
    check(lex("9223372036854775807")[0].integer == 9223372036854775807);
    check(lexErrors("18446744073709551616").length == 1);   // trop grand, même pour les 64 bits de 0x...
    check(lex("1e3")[0].decimal == 1000.0);
    check(lex("25e-1")[0].decimal == 2.5);
    check(kindsOf("1.max") == "[Integer, Dot, Name, End]");
    check(lex("'é'")[0].integer == 233);
    check(lex("'\\n'")[0].integer == 10);
    check(lex("'\\u{1F600}'")[0].integer == 0x1F600);
}

test "découpe un texte autour de ses \${...}" {
    let tokens = lex("\"a\${x}b\"");
    check("${tokens.map(t => t.kind)}"
        == "[StringStart, StringText, InsertStart, Name, InsertEnd, StringText, StringEnd, End]");
    check(tokens[1].text == "a");
    check(tokens[5].text == "b");
}

test "retire le décalage d'un texte sur plusieurs lignes" {
    let text = lex("let t = \"\"\"\n    un\n      deux\n    \"\"\";").filter(t => t.kind == Kind.StringText);
    check(text.map(t => t.text).join("") == "un\n  deux");
}

test "signale ce qui n'est pas du Gallop" {
    check(lexErrors("let x = \"abc").length == 1);
    check(lexErrors("/* sans fin").length == 1);
    check(lexErrors("let x = 3 # 4;")[0].startsWith("1:11 "));
    check(lexErrors("let x = 99999999999999999999;").length == 1);
}

// --- Parser -------------------------------------------------------------------------

private method(Program) parse(source: Source) { return Parser { source: source, tokens: Lexer(source).run() }.run(); }

private method(string[]) parseErrors(text: string) {
    let source = sourceOf(text);
    parse(source);
    return messagesOf(source.report);
}

// L'expression, avec toutes ses parenthèses : 1 + 2 * 3 donne (1 + (2 * 3)).
private method(string) grouped(text: string) {
    return groupedExpr(parse(sourceOf("let x = ${text};")).constants[0].value);
}

private method(string) groupedPattern(p: Pattern) {
    return match (p.kind) {
        Null => "null";
        Value(value) => groupedExpr(value);
        Range(range) => "${groupedExpr(range.first)}${if (range.isExclusive) "..<" else ".."}${groupedExpr(range.last)}";
        Case(owner, name, bindings, _) => "${if (owner != null) owner + "." else ""}${name}"
            + (if (bindings != null) "(${bindings.map(b => b.text).join(", ")})" else "");
        OneOf(patterns) => patterns.map(one => groupedPattern(one)).join(" or ");
    };
}

private method(string) groupedExpr(e: Expr) {
    let all = (list: Expr[]) => list.map(x => groupedExpr(x)).join(", ");
    return match (e.kind) {
        Integer(value) => "${value}";
        Variable(name) => name;
        Field(base, name) => "${groupedExpr(base)}.${name.text}";
        Call(receiver, name, args) =>
            "${if (receiver != null) groupedExpr(receiver) + "." else ""}${name.text}(${all(args)})";
        Index(base, index) => "${groupedExpr(base)}[${groupedExpr(index)}]";
        List(elements) => "[${all(elements)}]";
        If(condition, first, second) =>
            "(if ${groupedExpr(condition)} then ${groupedExpr(first)} else ${groupedExpr(second)})";
        Lambda(params, body) => "(${params.map(p => p.name.text).join(", ")} => ${groupedExpr(body)})";
        Unary(op, operand) => "(${opText(op)}${groupedExpr(operand)})";
        Binary(op, left, right) => "(${groupedExpr(left)} ${opText(op)} ${groupedExpr(right)})";
        Unwrap(operand) => "(${groupedExpr(operand)}!)";
        With(base, fields) => "(${groupedExpr(base)} with ${fields.map(f => "${f.name.text}: ${groupedExpr(f.value)}").join(", ")})";
        Leave(exit) => match (exit.kind) {
            Return(value) => if (value == null) "return" else "return ${groupedExpr(value)}";
            Throw(value) => "throw ${groupedExpr(value)}";
            Break => "break";
            else => "continue";
        };
        Let(name, value) => "(let ${name.text} = ${groupedExpr(value)})";
        Is(value, pattern) => "(${groupedExpr(value)} is ${groupedPattern(pattern)})";
        else => "?";
    };
}

test "respecte les priorités" {
    check(grouped("1 + 2 * 3") == "(1 + (2 * 3))");
    check(grouped("1 - 2 - 3") == "((1 - 2) - 3)");
    check(grouped("(1 + 2) * 3") == "((1 + 2) * 3)");
    check(grouped("a || b && c == d + 1") == "(a || (b && (c == (d + 1))))");
    check(grouped("-a * !b") == "((-a) * (!b))");
    check(grouped("-t[0].x") == "(-t[0].x)");
    check(grouped("a | b ^ c & d << e + f") == "(a | (b ^ (c & (d << (e + f)))))");
    check(grouped("a & b == c && d | e != f") == "(((a & b) == c) && ((d | e) != f))");
    check(grouped("a >> b >>> c > d") == "(((a >> b) >>> c) > d)");
    check(grouped("~a & -~b") == "((~a) & (-(~b)))");
    check(grouped("a ?? b | c") == "(a ?? (b | c))");
}

test "lit un test « is » comme une comparaison" {
    check(grouped("a is Vide && b") == "((a is Vide) && b)");
    check(grouped("a || b is Rond(r) && r > 3") == "(a || ((b is Rond(r)) && (r > 3)))");
    check(grouped("a + b is 1..9 || c") == "(((a + b) is 1..9) || c)");
    check(grouped("n is -1..<MAX == b") == "((n is -1..<MAX) == b)");
    check(grouped("a is Vide or 3..4 or null || c") == "((a is Vide or 3..4 or null) || c)");
    check(grouped("or is or or or") == "(or is or or or)");
    check(grouped("a ?? b is null") == "((a ?? b) is null)");
    check(grouped("!a.b(1) is Forme.Rond(_, x)") == "((!a.b(1)) is Forme.Rond(_, x))");
    check(grouped("is is is") == "(is is is)" && grouped("is + 1") == "(is + 1)");
    check(parseErrors("let x = a is (B, C);").length == 1);
}

test "lit ce qui suit une valeur" {
    check(grouped("a.b(1, 2)[3]") == "a.b(1, 2)[3]");
    check(grouped("t[0]! + 1") == "((t[0]!) + 1)");
    check(grouped("t.map(x => x + 1)") == "t.map((x => (x + 1)))");
    check(grouped("if (a) 1 else if (b) 2 else 3") == "(if a then 1 else (if b then 2 else 3))");
}

test "lit les noms donnés dans une condition" {
    check(grouped("if (let x = a && x > b) 1 else 2") == "(if ((let x = a) && (x > b)) then 1 else 2)");
    check(grouped("if (a && let x = b ?? c && let y = x) 1 else 2") == "(if ((a && (let x = (b ?? c))) && (let y = x)) then 1 else 2)");
    check(grouped("if (a && b || c && d) 1 else 2") == "(if ((a && b) || (c && d)) then 1 else 2)");
    check(grouped("if (a || b && c) 1 else 2") == "(if (a || (b && c)) then 1 else 2)");
    check(parseErrors("method main() { if (let x = a || let y = b) { } }").length == 2);
}

test "lit une copie dont des champs changent" {
    check(grouped("a.b with { x: 1 + 2, y: z }.y") == "(a.b with x: (1 + 2), y: z).y");
    check(grouped("a ?? b with { x: 1 }") == "(a ?? (b with x: 1))");
    check(grouped("-with with { with: with } with { }") == "(-((with with with: with) with ))");
    check(parseErrors("let a = p with { x = 3 };")[0].contains("Il manque « : »"));
    check(parseErrors("let a = p with { 3 };")[0].contains("Il manque le nom"));
    check(parseErrors("let a = p with (x: 3);").length > 0);
    check(parseErrors("let a = p with;").length > 0);
}

test "range les déclarations d'un fichier" {
    let source = sourceOf("""
        import outils.texte;
        let TAILLE = 16;
        private struct Point { x: int; y: int; }
        method main() { }
        test "rien" { }
        """);
    let program = parse(source);
    check(source.report.errors == 0);
    check(program.imports[0].text == "outils.texte");
    check(program.constants[0].name.text == "TAILLE");
    check(program.types[0].isPrivate);
    check(program.types[0].fields.map(f => f.name.text) == ["x", "y"]);
    check(program.methods.length == 1);
    check(program.tests[0].name.text == "rien");
}

test "ne signale une faute de frappe qu'une fois" {
    let errors = parseErrors("method main() {\n    let x = 1\n    let y = (2;\n    println(x);\n}\n");
    check(errors.length == 2);
    check(errors[0].startsWith("2:14 "));               // juste après le 1, où manque le « ; »
    check(errors[1].startsWith("3:15 "));
    check(parseErrors("method main() { { { }").filter(m => !m.endsWith("Ouvert ici")).length == 1);
}

test "refuse un programme trop imbriqué au lieu de remplir la pile" {
    var open = "";
    for (let i in 1..5000) { open += "("; }
    check(parseErrors("let x = ${open}1;")[0].contains("trop de blocs les uns dans les autres"));
}

// --- Fichiers importés ----------------------------------------------------------------

test "charge chaque fichier une seule fois" {
    let folder = createTempFolder()!;
    check(writeFile("${folder}/a.gp", "import b;\nimport c;\n"));
    check(writeFile("${folder}/b.gp", "import c;\n"));
    check(writeFile("${folder}/c.gp", "import a;\nimport absent;\n"));
    let source = Source { path: "${folder}/a.gp", text: readFile("${folder}/a.gp")! };
    source.report.colored = false;
    let modules = loaded(source);

    check(modules.map(m => m.name) == ["a", "b", "c"]);
    check(modules[0].imports == [1, 2]);
    check(modules[1].imports == [2]);
    check(modules[2].imports == [0, null]);     // a et c s'importent l'un l'autre
    check(source.report.errors == 1);
    check(source.report.messages[0].text.contains("Je ne trouve pas le fichier « ${folder}/absent.gp »"));
}

// --- Types --------------------------------------------------------------------------

class Checked {
    let source: Source;
    let program: Declarations;
    let checker: Checker;
    let typed: TypedProgram;

    // La valeur de la dernière variable déclarée dans main.
    method(Value) last() {
        let statements = typed.methods.find(m => m.symbol == program.main)!.body.statements;
        let last = statements.last();
        return if (last.kind is Let(_, value)) value! else checker.invalid(last.span);
    }
}

private method(Checked) analyse(text: string) {
    let source = sourceOf(text);
    let program = Declarations(loaded(source));
    let checker = Checker(program);
    program.run();
    return Checked { source: source, program: program, checker: checker, typed: checker.run() };
}

// Les erreurs, sans les notes qui les accompagnent.
private method(string[]) errorsOf(text: string) {
    return analyse(text).source.report.messages.filter(m => m.severity == Severity.Error).map(textOf);
}

// Le type de cette expression, dans un programme qui contient déjà ces déclarations.
private method(string) typeOf(declarations: string, text: string) {
    let result = analyse("${declarations} method main() { let x = ${text}; }");
    return if (result.source.report.errors > 0) messagesOf(result.source.report)[0] else typeName(result.last().type);
}
private method(string) typeOf(text: string) { return typeOf("", text); }

test "donne un type à chaque expression" {
    check(typeOf("1 + 2") == "int");
    check(typeOf("1 + 2.5") == "double");
    check(typeOf("[1, 2.5]") == "double[]");
    check(typeOf("[\"Zoé\": 12][\"Max\"]") == "int?");
    check(typeOf("[\"Zoé\": 12][\"Max\"] ?? 0") == "int");
    check(typeOf("if (true) 1 else null") == "int?");
    check(typeOf("[[null], [1]]") == "int?[][]");
    check(typeOf("[[1, null], [2.5], []]") == "double?[][]");
    check(typeOf("[\"a\": [null], \"b\": [\"x\"]]") == "string?[][string]");
    check(typeOf("\"12\".toInt()") == "int?");
    check(typeOf("[1, 2].map(n => \"\${n}\")") == "string[]");
}

test "choisit la surcharge qui convient le mieux" {
    let methods = "method(int) f(x: int) { return x; } method(string) f(x: double) { return \"\"; }";
    check(typeOf(methods, "f(1)") == "int");
    check(typeOf(methods, "f(1.5)") == "string");
}

test "calcule les constantes d'avance" {
    let program = analyse("let A = 2; let B = A * 8 - 1; method main() { let t: int[B] = [0; B]; }").program;
    let size = program.constants[1].value!;
    check(size.kind is Integer(value) && value == 15);
    let bits = analyse("let A = 1 << 4 | 0b11; let B = ~A & 0xFF; let C = -1 >>> 60 ^ 1; let D = true ^ (A > 3); method main() { }").program.constants;
    check(bits.map(c => match (c.value!.kind) { Integer(n) => n; Boolean(b) => (if (b) 1 else 0); else => -1; }) == [19, 236, 14, 0]);
    check(errorsOf("let A = 1 << 2 - 3; method main() { }").length == 1);
}

test "suit ce qui peut être null" {
    check(errorsOf("method(int) f(n: int?) { if (n != null) { return n; } return 0; }").length == 0);
    check(errorsOf("method(int) f(n: int?) { if (n == null) { return 0; } return n; }").length == 0);
    check(errorsOf("method(int) f(n: int?) { return n; }").length == 1);
    let lost = "if (n != null) { n = null; return n; }";
    check(errorsOf("method(int) f(m: int?) { var n = m; ${lost} return 0; }").length == 1);
}

test "compare une valeur qui peut être null, et en apprend quelque chose" {
    let f = (body: string) => errorsOf("class C { var n: int = 0; var m: int? = null; } method(int) f(n: int?, m: int?, c: C?) { ${body} return 0; }").length;
    check(f("if (n == 3) { return n; }") == 0);
    check(f("if (3 == n) { return n; }") == 0);
    check(f("if (n != 3) { return 0; } return n;") == 0);
    check(f("if (n == 3 && n > 2) { return n; }") == 0);
    check(f("if (c?.n == 3) { return c.n; }") == 0);
    check(f("if (n != 3) { return n; }") == 1);
    check(f("if (n == m) { return n; }") == 1);         // les deux peuvent être null
    check(f("if (n == 3 || m == 3) { return n; }") == 1);
    check(f("if (n < 3) { return 1; }") == 1);
    check(f("if (n == \"a\") { return 1; }") == 1);
    check(f("if (c?.m == m) { return c.n; }") == 1);
}

test "s'en va quand une valeur est null" {
    check(grouped("a ?? return") == "(a ?? return)");
    check(grouped("a ?? b ?? return c ?? d") == "(a ?? (b ?? return (c ?? d)))");
    check(grouped("f(a ?? throw e, b ?? break)") == "f((a ?? throw e), (b ?? break))");
    let f = (body: string) => errorsOf("exception E { } method(int) f(s: string?, n: int?) { ${body} }").length;
    check(f("let t = s ?? return 0; return t.length + s.length;") == 0);
    check(f("s ?? throw E { }; return s.length;") == 0);
    check(f("return n ?? return 3;") == 0);
    check(f("while (true) { let t = s ?? break; if (t == \"\") { n ?? continue; } } return n ?? 0;") == 0);
    check(f("while (true) { s ?? break; } return s.length;") == 1);     // la boucle s'arrête justement quand s est null
    check(f("if (n == 3) { s ?? return 0; } return s.length;") == 1);
    check(f("let t = s ?? return; return 1;") == 1);
    check(f("let t = s ?? break; return 1;") == 1);
    check(f("let t: int = s ?? return 0; return t;") == 1);
}

test "ne calcule la suite de « ?. » que si l'objet n'est pas null" {
    let f = (body: string) => errorsOf("class C { var n: int = 0; var c: C? = null; let t: int[] = []; } method f(c: C?) { ${body} }");
    check(f("println(c?.t.length ?? 0);").length == 0);
    check(f("println(c?.t[c.n] ?? 0);").length == 0);
    check(f("println(c?.c?.t.length ?? 0);").length == 0);
    check(f("c?.n = 3; c?.n += c.n; c?.t[0]++; c?.c?.n = 1; c?.c = null;").length == 0);
    check(f("println(c?.c.n ?? 0);").length == 1);
    check(f("println((c?.t).length ?? 0);").length == 1);
    check(f("(c?.n) = 3;").length == 1);
    check(f("c?.n = 3; println(c.n);").length == 1);
}

test "explique « is » avec ses propres mots" {
    let animaux = "class A { } class B extends A { } class C extends B { } method f(b: B) { ";
    check(!errorsOf("${animaux} println(b is A); }")[0].contains("else"));
    check(errorsOf("${animaux} match (b) { A => { } else => { } } }")[0].endsWith("écris « else »."));
}

test "compte les valeurs d'un tableau constant" {
    let typesOf = (text: string) => analyse(text + " method main() { }").program.constants.map(c => typeName(c.type));
    check(typesOf("let A = [1, 2, 3]; let B = [1, 2.5]; let C = [[1, 2], [3, 4]]; let D = [0; 4];") == ["int[3]", "double[2]", "int[2][2]", "int[4]"]);
    check(errorsOf("let A = []; method main() { }").length == 1);
    check(typesOf("let A = [[1, 2], [3]]; let B = [[], [1]]; let C = [[[1, 2]], [[3, 4], [5, 6]]]; let D = A[1];") == ["int[][2]", "int[][2]", "int[2][][2]", "int[1]"]);
    check(errorsOf("let A = [[], []]; method main() { }").length == 1);
    check(errorsOf("let A = [[1, 2], [3]]; method main() { A[1].push(4); A[1][0] = 5; let b = A[1]; b.push(6); }").length == 2);
    check(errorsOf("let A: int[2] = [1, 2, 3]; method main() { }").length == 1);
}

test "montre l'endroit exact d'une erreur" {
    let errors = errorsOf("""
        method(int) double2(n: int) { return n * 2; }
        method main() {
            println(double2("deux"));
            println(inconnu);
        }
        """);
    check(errors.length == 2);
    check(errors[0].startsWith("3:21 "));
    check(errors[1].startsWith("4:13 "));
    check(errors[1].contains("« inconnu »"));
}

test "vérifie qu'une méthode renvoie toujours une valeur" {
    check(errorsOf("method(int) f(b: bool) { if (b) { return 1; } }").length == 1);
    check(errorsOf("method(int) f(b: bool) { if (b) { return 1; } else { return 2; } }").length == 0);
    check(errorsOf("method(int) f() { while (true) { } }").length == 0);
}

test "vérifie les cas d'un match" {
    let start = "enum Feu { Rouge, Orange, Vert } method(int) f(x: Feu) { return match (x) { Rouge => 1; ";
    check(errorsOf(start + "Orange, Vert => 2; }; }").length == 0);
    check(errorsOf(start + "else => 2; }; }").length == 0);
    let errors = errorsOf(start + "Orange => 2; }; }");
    check(errors.length == 1);
    check(errors[0].contains("Vert"));
    check(errorsOf(start + "Rouge => 3; else => 2; }; }").length == 1);
}

test "protège ce qui est « let » ou « private »" {
    let start = "struct Point { x: int; method avance() { x += 1; } } ";
    check(errorsOf(start + "method main() { var p = Point { x: 1 }; p.avance(); }").length == 0);
    check(errorsOf(start + "method main() { let p = Point { x: 1 }; p.avance(); }").length == 1);
    let chest = "class Coffre { private var code: int = 7; method(int) lit() { return code; } } ";
    check(errorsOf(chest).length == 0);
    check(errorsOf(chest + "method(int) f(c: Coffre) { return c.code; }").length == 1);
    check(errorsOf(chest + "class Voleur { method(int) f(c: Coffre) { return c.code; } }").length == 1);
}

test "une classe tient les promesses de ses interfaces" {
    let start = "interface Animal { method(string) cri(); } class Chien implements Animal { ";
    check(errorsOf(start + "method(string) cri() { return \"Ouaf\"; } }").length == 0);
    check(errorsOf(start + "}")[0].contains("cri"));
    check(errorsOf(start + "method(int) cri() { return 1; } }").length == 1);
}

private let GENERICS = """
    struct Paire<A, B> { a: A; b: B; }
    enum Option<T> { Rien, Un(valeur: T) }
    class Pile<T> { var t: T[] = []; method(T) total() { return t.sum(); } static method(Pile<T>) vide() { return Pile { }; } }
    interface Source<T> { method(T) lit(); }
    class Fixe<T> implements Source<T> { let x: T; method(T) lit() { return x; } }
    method(T?) premier<T>(t: T[]) { return null; }
    method(U[]) change<T, U>(t: T[], f: (T) => U) { return []; }
    method(T) lisDans<T>(s: Source<T>) { return s.lit(); }
    method(V[K]) paires<K, V>(k: K, v: V[]) { return []; }

    """;

test "devine les types génériques" {
    let type = (text: string) => typeOf(GENERICS, text);
    check(type("Paire { a: 1, b: [\"x\"] }") == "Paire<int, string[]>");
    check(type("Option.Un(Option.Un('a'))") == "Option<Option<char>>");
    check(type("premier([1, 2.5])") == "double?");
    check(type("premier([null, 1])") == "int?");
    check(type("change([1, 2], x => \"\${x}\")") == "string[]");
    check(type("change([1, 2], x => [Paire { a: x, b: x * 0.5 }])") == "Paire<int, double>[][]");
    check(type("lisDans(Fixe { x: 'a' })") == "char");
    check(type("paires(\"a\", [1])") == "int[string]");
    check(type("[Option.Rien, Option.Un(2)]") == "Option<int>[]");
    check(type("if (true) Option.Un(1.5) else Option.Rien") == "Option<double>");
    check(type("Pile<int>.vide()") == "Pile<int>");
    check(type("Pile<int> { }.total") == "() => int");
    check(type("Pile { }").contains("Je n'arrive pas à deviner T"));
    check(type("Paire { a: 1, b: [] }").contains("Je n'arrive pas à deviner B"));
}

test "le type attendu décide avant les données" {
    let isRight = (type: string, text: string) => errorsOf("${GENERICS}method main() { let x: ${type} = ${text}; }").length == 0;
    check(isRight("Paire<double, string?>", "Paire { a: 1, b: null }"));
    check(isRight("Option<int>", "Option.Rien"));
    check(isRight("Source<double>", "Fixe { x: 1 }"));
    check(isRight("double[]", "change([1], x => x)"));
    check(isRight("(int[]) => int?", "premier"));
    check(isRight("Pile<int>[string]", "[\"a\": Pile { }]"));
    check(!isRight("Pile<double>", "Pile<int> { }"));
    check(!isRight("Paire<int, int>", "Paire { a: 1, b: \"x\" }"));
}

test "vérifie un corps générique pour chaque type utilisé" {
    let errors = (text: string) => errorsOf("${GENERICS}method main() { ${text} }");
    check(errors("let p = Pile<string> { };").length == 0);     // total n'est pas appelée
    check(errors("Pile<int> { }.total();").length == 0);
    check(errors("Pile<string> { }.total();").length == 1);
    check(errors("Pile<string> { }.total(); Pile<string> { }.total(); Pile<char> { }.total();").length == 1);
    check(errorsOf("method f<T>(x: T) { inconnu(); x.foo(); } method main() { }").length == 1);
    check(errorsOf("method f<T>(x: T) { inconnu(); } method main() { f(1); f(\"a\"); }").length == 1);
}

test "distingue un type choisi d'une comparaison" {
    check(grouped("a < b") == "(a < b)");
    check(grouped("a < b && c > (d)") == "((a < b) && (c > d))");
    check(parseErrors("method main() { f(a < b, c > d); }").length == 0);
    check(parseErrors("method main() { f(a < b, c > (d)); let x = P<int>(1); let y = P<P<int?>[], (A) => B> { }; }").length == 0);
    check(parseErrors("method main() { let x = P<int>.f(); let y = a < 3 > b; }").length == 0);
    check(grouped("a < b >> (c)") == "(a < (b >> c))");
    check(parseErrors("method main() { let x = P<P<P<int>>> { }; f(a < b, c >> (d)); a >>= 1; a >>>= 2; }").length == 0);
    check(parseErrors("method main() { let x = a > > b; }").length == 1);
}

// --- Exécutable ---------------------------------------------------------------------

private method(int[]) built(text: string, isTest: bool) { return built(text, isTest, Target.Linux); }
private method(int[]) built(text: string, isTest: bool, target: Target) {
    let source = sourceOf(text);
    let loader = Loader(source, plainProject("", source.report), [], false);
    loader.needsEngine = true;
    loader.target = target;
    let program = Declarations(loader.run());
    let checker = Checker(program);
    program.run();
    return Generator(program, checker.run(), false, isTest, false, target, isTest, code => []).run();
}

private method(bool) holds(bytes: int[], text: string) {
    let wanted = text.toBytes();
    for (let i in 0..bytes.length - wanted.length) {
        if (bytes[i] == wanted[0] && bytes.slice(i, i + wanted.length) == wanted) { return true; }
    }
    return false;
}

test "un même programme donne toujours le même exécutable" {
    let text = "class Chat { let nom: string; } method main() { let c = Chat { nom: \"Mia\" }; println(c.nom); }";
    let bytes = built(text, false);
    check(bytes.slice(0, 4) == [0x7F, 0x45, 0x4C, 0x46]);
    check(bytes == built(text, false));
}

test "les tests ne vont que dans l'exécutable de « gallop test »" {
    let text = "method main() { println(1); } test \"addition\" { check(1 + 1 == 2); }";
    check(!holds(built(text, false), "addition"));
    check(holds(built(text, true), "addition"));
}

// Windows est bien plus strict que Wine : une seule de ces règles oubliée, et il refuse le fichier sans dire pourquoi.
private method(string[]) problemsOf(b: int[], hasWindow: bool) {
    let problems: string[] = [];
    let need = (isGood: bool, what: string) => { if (!isGood) { problems.push(what); } };
    let n = (at: int, size: int) => b.littleIntAt(at, size);
    let head = n(60, 4);
    need(b[0] == 0x4D && b[1] == 0x5A && n(head, 4) == 0x4550 && n(head + 4, 2) == 0x8664, "le début");
    let more = head + 24;
    let page = n(more + 32, 4);
    let unit = n(more + 36, 4);
    let headers = n(more + 60, 4);
    need(n(more, 2) == 0x20B && page == 4096 && unit == 512 && headers % unit == 0 && n(more + 108, 4) == 16, "les tailles");
    need(n(more + 68, 2) == (if (hasWindow) 2 else 3), "le terminal");
    let first = more + n(head + 20, 2);
    let count = n(head + 6, 2);
    need(first + count * 40 <= headers, "la place de l'en-tête");
    var next = page;                        // chaque partie suit la précédente, sans trou
    let start = n(more + 16, 4);
    let imports = n(more + 120, 4);
    var hasStart = false;
    for (let i in 0..<count) {
        let part = first + i * 40;
        let size = n(part + 8, 4);
        let place = n(part + 12, 4);
        let stored = n(part + 16, 4);
        let from = n(part + 20, 4);
        need(size > 0 && place == next && stored % unit == 0 && from % unit == 0 && from + stored <= b.length, "la partie");
        next = (place + size + page - 1) / page * page;
        let rights = n(part + 36, 4);
        need(rights >> 29 & 1 == 0 || rights >> 31 & 1 == 0, "les droits");         // ce qui s'exécute ne se modifie pas
        if (start >= place && start < place + size) { hasStart = rights >> 29 & 1 == 1; }
        if (imports < place || imports >= place + size) { continue; }
        // Ce dont il a besoin, puis une ligne de zéros.
        var at = from + imports - place;
        var libraries = 0;
        while (n(at + 12, 4) != 0) { need(n(at + 16, 4) > 0, "les fonctions"); libraries++; at += 20; }
        need(libraries > 0 && n(more + 124, 4) == (libraries + 1) * 20, "les bibliothèques");
    }
    need(hasStart && n(more + 56, 4) == next, "la fin");
    return problems;
}

test "un programme pour Windows suit les règles de ses fichiers" {
    let text = "method main() { println(\"bonjour\"); }";
    let bytes = built(text, false, Target.Windows);
    check(problemsOf(bytes, false) == []);
    check(holds(bytes, "kernel32.dll"));
    check(!holds(bytes, "gdi32.dll"));         // il n'ouvre pas de fenêtre
    check(bytes == built(text, false, Target.Windows));
    let game = built("method main() { Window(\"Jeu\", 100, 100).show(); }", false, Target.Windows);
    check(problemsOf(game, true) == []);
    check(holds(game, "gdi32.dll"));
    let tasks = built("method main() { println(start(() => 1).wait()); }", false, Target.Windows);
    check(problemsOf(tasks, false) == []);
}
