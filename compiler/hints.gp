// Les types qu'un éditeur affiche dans le code, là où ils ne sont pas écrits : let total = calcule(); montre « : int ».
import analysis;
import fixes;
import names;
import source;
import token;
import type;

struct Hint {
    at: int;                // juste après le nom
    text: string;
    isWritable: bool;       // on peut l'écrire vraiment à cet endroit
}

private let LONGEST = 40;

// Ceux des variables et des constantes de cette portion du fichier.
method(Hint[]) hintsIn(a: Analysis, area: Span) {
    let list: Hint[] = [];
    let tokens = a.tokens;
    for (let i in a.names().firstFrom(area.start)..<tokens.length - 1) {
        if (tokens[i].start > area.end()) { break; }
        if (i == 0 || tokens[i].kind != Kind.Name) { continue; }
        let isSecond = i > 4 && tokens[i - 1].kind == Kind.Comma && tokens[i - 3].kind == Kind.Let && tokens[i - 5].kind == Kind.For;
        let isDeclared = tokens[i - 1].kind == Kind.Let || tokens[i - 1].kind == Kind.Var;
        if (!isDeclared && !isSecond || !a.names().isSure(i)) { continue; }
        let isLoop = tokens[i + 1].kind != Kind.Assign;
        if (if (isLoop) !isUseful(tokens, i) else saysType(a.names(), i + 2)) { continue; }

        // Dans une classe générique, chaque version a peut-être le sien.
        let writer = Writer { analysis: a };
        let texts: string[] = [];
        for (let thing in a.names().thingsAt(i)) {
            let type = match (thing) { Variable(variable, _) => variable.type; Constant(symbol) => symbol.type; else => null; };
            let text = if (type != null && isShown(type)) writer.typeText(type) else "";
            if (!texts.contains(text)) { texts.push(text); }
        }
        if (texts.length != 1 || texts[0] == "") { continue; }
        let isLong = texts[0].length > LONGEST;
        let isNamed = tokens[i - 1].kind == Kind.Let && isInCondition(tokens, i - 2);
        list.push(Hint {
            at: tokens[i].span().end(), text: if (isLong) texts[0].substring(0, LONGEST - 1) + "…" else texts[0],
            isWritable: !isLoop && !isNamed && !isLong && writer.isExact && writer.imports.length == 0
        });
    }
    return list;
}

// if (let x = ...) : le nom d'une valeur testée. Son type ne s'écrit pas.
private method(bool) isInCondition(tokens: Token[], i: int) {
    if (i < 1 || tokens[i].kind == Kind.And) { return i > 0; }
    return tokens[i].kind == Kind.LeftParen && (tokens[i - 1].kind == Kind.If || tokens[i - 1].kind == Kind.While);
}

private method(bool) isShown(type: Type) {
    return match (type.shape) { Error, Untyped, Lambda, Null, Void, Param, AnyException => false; else => true; };
}

// for (let x in noms) : oui. for (let i in 1..10) : non, ni pour l'indice de for (let i, x in noms).
private method(bool) isUseful(tokens: Token[], i: int) {
    if (tokens[i + 1].kind == Kind.Comma) { return false; }
    if (tokens[i + 1].kind != Kind.In) { return false; }
    var depth = 0;
    for (let k in i + 2..<tokens.length) {
        match (tokens[k].kind) {
            LeftParen, LeftBrace, LeftBracket, StringStart, InsertStart => depth++;
            RightParen, RightBrace, RightBracket, StringEnd, InsertEnd => { if (depth == 0) { return true; } depth--; }
            To, Until => { if (depth == 0) { return false; } }
            else => {}
        }
    }
    return false;
}

// La valeur qui commence là dit-elle déjà son type ? 12, "texte", Point { ... }, Joueur("Zoé"), Direction.Nord ou int(x).
private method(bool) saysType(names: Names, first: int) {
    let tokens = names.tokens;
    let ends = (i: int) => tokens[i + 1].kind == Kind.Semicolon || tokens[i + 1].kind == Kind.End;
    let closes = (open: int) => {
        let close = closingOf(tokens, open);
        return close != null && ends(close);
    };
    match (tokens[first].kind) {
        Integer, Decimal, Character, True, False => return ends(first);
        Minus => return ends(first + 1);
        StringStart, IntType, FloatType, DoubleType, BoolType, CharType, StringType => {
            let isText = tokens[first].kind == Kind.StringStart;
            return isText && closes(first) || !isText && tokens[first + 1].kind == Kind.LeftParen && closes(first + 1);
        }
        Name => {}
        else => return false;
    }
    var last = first;
    while (tokens[last + 1].kind == Kind.Dot && tokens[last + 2].kind == Kind.Name) { last += 2; }
    let isType = match (names.thingAt(last)) {
        Type, Case => true;
        Method(target) => target.decl.isConstructor;
        else => false;
    };
    if (!isType) { return false; }
    var next = last + 1;
    if (tokens[next].kind == Kind.Less) {       // Pile<int>()
        while (next < tokens.length - 1 && tokens[next].kind != Kind.LeftParen && tokens[next].kind != Kind.LeftBrace) { next++; }
    }
    let isOpen = tokens[next].kind == Kind.LeftParen || tokens[next].kind == Kind.LeftBrace;
    return if (isOpen) closes(next) else ends(last);
}

test "affiche les types qui ne sont pas écrits" {
    let shown = (text: string) => {
        let program = """
            struct Point { x: int; }
            enum Sens { Haut, Bas(n: int) }
            class Pile<T> { let t: T[] = []; method(T) haut() { let h = t[0]; return h; } }
            method(int) total(t: int[]) { return t.sum(); }
            method main() {
                let noms: string[int] = [];
                ${text}
            }
            """;
        let a = analyseFile("jeu.gp", program, [], null);
        return hintsIn(a, Span { start: 0, length: program.length }).map(h => program.substring(0, h.at).split(' ').pop() + ": " + h.text);
    };
    check(shown("let a = total([1]); var b = a * 2.5;") == ["a: int", "b: double"]);
    check(shown("let a = 1; let b = \"x\"; let c = -2; let d = Point { x: 1 }; let e = int(2.5); let f = 'c';") == []);
    check(shown("let a = Sens.Haut; let b = Sens.Bas(2); let c = Pile<int>(); let d: int = total([]);") == []);
    check(shown("let p = Point { x: 1 }.x; let q = \"ab\".length; let r = [Point { x: 1 }];") == ["p: int", "q: int", "r: Point[]"]);
    check(shown("for (let k, v in noms) { } for (let i in 1..3) { } for (let c in \"ab\") { }") == ["v: string", "c: char"]);
    check(shown("let a = absent(); let b = noms[1];") == ["b: string?"]);
    let written = (text: string) => {
        let a = analyseFile("jeu.gp", "method f(n: string?) { ${text} }", [], null);
        return hintsIn(a, Span { start: 0, length: 200 }).map(h => "${h.text} ${h.isWritable}");
    };
    check(written("if (let a = n) { } while (let b = n && let c = b.toInt()) { } let d = n;") == ["string false", "string false", "int false", "string? true"]);
}
