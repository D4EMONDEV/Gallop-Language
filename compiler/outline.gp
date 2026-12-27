// Le plan d'un fichier, pour un éditeur : ce qu'il déclare, et l'étendue de chaque déclaration.
import analysis;
import ast;
import source;
import token;

enum Entry { Class, Struct, Enum, Interface, Case, Field, Constant, Method, Function, Constructor, Test }

class Item {
    let name: string;
    let detail: string;
    let entry: Entry;
    let isPrivate: bool;
    var span: Span;         // toute la déclaration
    let nameSpan: Span;
    let host: string;       // le type auquel s'ajoute cette méthode ; vide pour toutes les autres
    let children: Item[] = [];

    // DateTime.nomDuMois
    method(string) fullName() { return if (host != "") "${host}.${name}" else name; }
}

method(Item[]) outlineOf(text: string, tokens: Token[], tree: Program) {
    let outline = Outline { text: text, tokens: tokens };
    let items: Item[] = [];
    for (let c in tree.constants) { outline.add(items, c.name, Entry.Constant, "", c.isPrivate); }
    for (let t in tree.types) { outline.add(items, t); }
    for (let m in tree.methods) { outline.add(items, m, Entry.Function); }
    for (let m in tree.added) { outline.add(items, m, Entry.Method); }
    for (let m in tree.tests) { outline.add(items, m, Entry.Test); }
    items.sortBy(i => i.span.start);
    return items;
}

private class Outline {
    let text: string;
    let tokens: Token[];

    method(Item?) add(items: Item[], name: Name, entry: Entry, detail: string, isPrivate: bool) {
        return add(items, name, entry, detail, isPrivate, null);
    }

    method(Item?) add(items: Item[], name: Name, entry: Entry, detail: string, isPrivate: bool, host: TypeRef?) {
        let at = rankOf(name);
        if (at == null || name.text == MISSING_NAME) { return null; }   // dans un programme incomplet
        let label = match (entry) {
            Test => "test \"${name.text}\"";
            Constructor => tokens[at].text;     // un constructeur porte le nom de sa classe
            else => name.text;
        };
        var from = at;
        let isMethod = entry is Method || entry is Function;
        while (isMethod && from > 0 && tokens[from].kind != Kind.Method) { from--; }     // le type devant son nom peut avoir des virgules
        let start = tokens[if (isMethod) firstWord(from) else startOf(from)].start;
        let last = tokens[endOf(at, entry)].span().end();
        let span = Span { start: start, length: max(last, name.span.end()) - start };
        let item = Item {
            name: label, detail: detail, entry: entry, isPrivate: isPrivate, span: span, nameSpan: name.span,
            host: if (host != null) textOf(host.span) else ""
        };
        items.push(item);
        return item;
    }

    method add(items: Item[], m: Method, entry: Entry) {
        add(items, m.name, entry, if (m.isTest) "" else paramsOf(m.name), m.isPrivate, m.host);
    }

    method add(items: Item[], t: TypeDecl) {
        let entry = match (t.kind) {
            Class => Entry.Class;
            Struct, Exception => Entry.Struct;
            Enum => Entry.Enum;
            Interface => Entry.Interface;
            Foreign => Entry.Class;
        };
        let item = add(items, t.name, entry, "", t.isPrivate) ?? return;
        let children = item.children;
        for (let c in t.cases) { add(children, c.name, Entry.Case, paramsOf(c.name), false); }
        for (let c in t.statics) { add(children, c.name, Entry.Constant, "", c.isPrivate); }
        for (let f in t.fields) { add(children, f.name, Entry.Field, textOf(f.type.span), f.isPrivate); }
        for (let m in t.constructors) { add(children, m, Entry.Constructor); }
        let cleanup = t.cleanup;
        if (cleanup != null) { add(children, cleanup, Entry.Constructor); }
        for (let m in t.methods) { add(children, m, Entry.Method); }
        children.sortBy(i => i.span.start);
        // S'il manque des accolades, un membre peut dépasser de son type, ce qu'un éditeur refuserait.
        for (let c in children) {
            let start = min(item.span.start, c.span.start);
            let end = max(item.span.end(), c.span.end());
            item.span = Span { start: start, length: end - start };
        }
    }

    method(string) textOf(span: Span) { return text.substring(span.start, min(span.end(), text.length)).replace("\n", " "); }

    method(int?) rankOf(name: Name) {
        var low = 0;
        var high = tokens.length;
        while (low < high) {
            let middle = (low + high) / 2;
            if (tokens[middle].start < name.span.start) { low = middle + 1; } else { high = middle; }
        }
        return if (low < tokens.length && tokens[low].start == name.span.start) low else null;
    }

    // Ce qui est écrit entre les parenthèses après ce nom, avec elles ; vide s'il n'y en a pas.
    method(string) paramsOf(name: Name) {
        let at = rankOf(name);
        if (at == null || at + 1 >= tokens.length || tokens[at + 1].kind != Kind.LeftParen) { return ""; }
        var depth = 0;
        for (let i in at + 1..<tokens.length) {
            depth += depthOf(tokens[i].kind);
            if (depth == 0) {
                let start = tokens[at + 1].start;
                return textOf(Span { start: start, length: tokens[i].span().end() - start });
            }
        }
        return "";
    }

    // Le premier jeton de la déclaration de ce nom : « private », « method »...
    method(int) startOf(at: int) {
        var depth = 0;
        for (let i in at - 1..0 by -1) {
            let kind = tokens[i].kind;
            if (depth == 0) {
                match (kind) { Semicolon, Comma, LeftBrace, RightBrace, LeftParen => return i + 1; else => {} }
            }
            depth -= depthOf(kind);
        }
        return 0;
    }

    // De même pour une méthode, à partir du mot « method » : rien ne la sépare du dernier cas d'un enum.
    method(int) firstWord(at: int) {
        var first = at;
        while (first > 0 && opensMethod(tokens[first - 1].kind)) { first--; }
        return first;
    }

    // Son dernier jeton : « } », « ; », ou ce qui précède la virgule d'un cas.
    method(int) endOf(at: int, entry: Entry) {
        let hasBody = match (entry) { Case, Field, Constant => false; else => true; };
        var depth = 0;
        for (let i in at..<tokens.length) {
            let kind = tokens[i].kind;
            depth += depthOf(kind);
            if (depth < 0 || depth == 0 && kind == Kind.Comma || entry is Case && i > at && depth == 0 && opensMethod(kind)) { return i - 1; }
            if (depth == 0 && (kind == Kind.Semicolon || kind == Kind.RightBrace && hasBody)) { return i; }
        }
        return tokens.length - 1;
    }
}

// « method », ou un mot qui se met devant.
private method(bool) opensMethod(kind: Kind) {
    return match (kind) { Method, Private, Public, Protected, Static, Abstract, Override => true; else => false; };
}

// Ce que ce jeton ouvre ou ferme.
private method(int) depthOf(kind: Kind) {
    return match (kind) {
        LeftBrace, LeftParen, LeftBracket, StringStart, InsertStart => 1;
        RightBrace, RightParen, RightBracket, StringEnd, InsertEnd => -1;
        else => 0;
    };
}

test "donne le plan d'un fichier" {
    let text = """
        let N: int[2] = [1, 2];
        private class A {
            let f: (int, int) => int;
            constructor() { f = (a, b) => a; }
            method(int[string]) m(x: int, y: string) { return ["a": 1]; }
        }
        enum E { Vide, Rond(rayon: double) }
        enum F { Un(n: int) private method(int) f() { return 1; } }
        interface I { method(int) i(); }
        struct S { p: P = P { x: 1 }; }
        method main() { println("\${1}"); }
        private method(int) int[string].total(x: int) { return x; }
        test "un essai" { check(true); }
        """;
    let shown: string[] = [];
    let show = (i: Item) => {
        let all = text.substring(i.span.start, i.span.end()).split('\n');
        shown.push("${i.entry} ${i.fullName()}${i.detail} | ${all[0]}${if (all.length > 1) "..." + all.pop() else ""}");
    };
    for (let item in analyseFile("jeu.gp", text, [], null).outline()) {
        show(item);
        for (let c in item.children) { show(c); }
    }
    check(shown.join("\n") == """
        Constant N | let N: int[2] = [1, 2];
        Class A | private class A {...}
        Field f(int, int) => int | let f: (int, int) => int;
        Constructor constructor() | constructor() { f = (a, b) => a; }
        Method m(x: int, y: string) | method(int[string]) m(x: int, y: string) { return ["a": 1]; }
        Enum E | enum E { Vide, Rond(rayon: double) }
        Case Vide | Vide
        Case Rond(rayon: double) | Rond(rayon: double)
        Enum F | enum F { Un(n: int) private method(int) f() { return 1; } }
        Case Un(n: int) | Un(n: int)
        Method f() | private method(int) f() { return 1; }
        Interface I | interface I { method(int) i(); }
        Method i() | method(int) i();
        Struct S | struct S { p: P = P { x: 1 }; }
        Field pP | p: P = P { x: 1 };
        Function main() | method main() { println("\${1}"); }
        Method int[string].total(x: int) | private method(int) int[string].total(x: int) { return x; }
        Test test "un essai" | test "un essai" { check(true); }
        """.trim());
}
