// Les paramètres de la méthode dont un éditeur est en train d'écrire l'appel.
import added;
import analysis;
import builtins;
import calls;
import checker;
import conversions;
import declarations;
import lexer;
import lookup;
import names;
import source;
import token;
import type;
import typed;
import workspace;

// Une des méthodes que l'on appelle peut-être.
struct Usage {
    text: string;       // method(double) distance(a: Point, b: Point)
    params: Span[];     // les portions de ce texte qui sont des paramètres
    help: string;
}

struct CallHelp {
    usages: Usage[];
    best: int;          // la première qui a assez de paramètres
    param: int;         // celui que l'on écrit
}

method(CallHelp?) helpAt(w: Workspace, path: string, text: string, offset: int) {
    let tokens = Lexer(Source { path: path, text: text }).run();
    var commas = 0;
    var depth = 0;
    for (let i in tokens.length - 1..0 by -1) {
        if (tokens[i].start >= offset || tokens[i].kind == Kind.End) { continue; }
        match (tokens[i].kind) {
            RightParen, RightBrace, RightBracket, StringEnd, InsertEnd => depth++;
            LeftParen => {
                if (depth == 0) {
                    if (isDeclared(tokens, i)) { return null; }
                    let usages = Caller { workspace: w, path: path, text: text, tokens: tokens, open: i, offset: offset }.run();
                    if (usages != null) { return if (usages.length > 0) helpFor(usages, commas) else null; }
                    commas = 0;     // de simples parenthèses : l'appel est peut-être autour
                } else { depth--; }
            }
            LeftBracket, StringStart, InsertStart => { if (depth == 0) { commas = 0; } else { depth--; } }
            LeftBrace => { if (depth == 0) { return null; } depth--; }
            Semicolon => { if (depth == 0) { return null; } }
            Comma => { if (depth == 0) { commas++; } }
            else => {}
        }
    }
    return null;
}

private method(CallHelp) helpFor(usages: Usage[], param: int) {
    let best = usages.map(u => u.params.length > param || param == 0 && u.params.length == 0).indexOf(true);
    return CallHelp { usages: usages, best: best ?? 0, param: param };
}

// Est-ce la parenthèse d'une déclaration, ou celle de « if », « for »... plutôt que celle d'un appel ?
private method(bool) isDeclared(tokens: Token[], open: int) {
    if (open == 0) { return true; }
    match (tokens[open - 1].kind) {
        If, While, For, Match, Catch, Method, Constructor, Destructor => return true;
        Name, Greater => {}
        else => return false;
    }
    let before = typeStart(tokens, open - 1) - 1;
    if (before < 0) { return true; }
    if (tokens[before].kind == Kind.Method) { return true; }
    if (tokens[before].kind != Kind.RightParen) { return false; }
    var depth = 0;                      // method(int) aire(
    for (let i in before..0 by -1) {
        if (tokens[i].kind == Kind.RightParen) { depth++; }
        if (tokens[i].kind == Kind.LeftParen) { depth--; }
        if (depth == 0) { return i > 0 && tokens[i - 1].kind == Kind.Method; }
    }
    return false;
}

private class Caller {
    let workspace: Workspace;
    let path: string;
    let text: string;
    let tokens: Token[];
    let open: int;          // la parenthèse de l'appel
    let offset: int;
    var analysis: Analysis? = null;
    let found: Usage[] = [];

    method(Kind) kindAt(i: int) { return if (i >= 0) tokens[i].kind else Kind.End; }

    // null si ce n'est pas un appel.
    method(Usage[]?) run() {
        let last = open - 1;
        match (kindAt(last)) {
            Super => {
                observe(tokens[last].start);
                let parent = home(last)?.parent;
                if (parent != null) { addConstructors(parent, home(last)); }
            }
            Name, Greater => {
                let start = typeStart(tokens, last);
                if (kindAt(start) != Kind.Name) { return null; }
                let isMember = kindAt(start - 1) is Dot or QuestionDot;
                if (isMember && start > 1) { addMember(start); } else { addName(start); }
                if (found.length == 0) { addFunction(last, tokens[start].text); }
                if (found.length == 0) { addKnown(start); }
            }
            RightParen, RightBracket, Bang => addFunction(last, "");
            else => return null;
        }
        return found;
    }

    // Analyse le fichier sans les parenthèses de l'appel, qui n'est pas fini, en observant l'expression qui finit là.
    method(Watch) observe(end: int) {
        let watch = Watch { end: end };
        analysis = analyseFile(path, text.substring(0, tokens[open].start) + " " + text.substring(callEnd()), workspace.openFiles, watch);
        return watch;
    }

    method(int) callEnd() {
        var depth = 0;
        for (let i in open + 1..<tokens.length) {
            match (tokens[i].kind) {
                LeftParen, LeftBrace, LeftBracket, StringStart, InsertStart => depth++;
                RightParen, RightBracket, StringEnd, InsertEnd => {
                    if (depth == 0) { return tokens[i].span().end(); }
                    depth--;
                }
                RightBrace => { if (depth == 0) { return max(tokens[i].start, offset); } depth--; }
                Semicolon => { if (depth == 0) { return max(tokens[i].start, offset); } }
                else => {}
            }
        }
        return max(offset, tokens[open].span().end());
    }

    method(TypeSymbol?) home(i: int) { return analysis!.names().ownerAt(i, false); }
    method(Scope) scope() { return analysis!.names().scope(); }

    // --- Trouver les méthodes ---

    method addMember(at: int) {
        let name = tokens[at].text;
        let last = at - 2;
        let watch = observe(tokens[last].span().end());
        let home = home(at);
        if (kindAt(last) == Kind.Super) {
            let parent = home?.parent;
            if (parent != null) { addMethods(parent, name, false, home); }
            return;
        }
        let words = wordsAt(tokens, typeStart(tokens, last));
        let type = watch.type;
        let isKnown = type != null && !isError(type);
        let isVariable = isKnown || watch.scope.any(v => v.name == words.split('.')[0]);
        let owner = if (isVariable) null else scope().findType(words);
        if (owner != null) {
            let which = owner.findCase(name);
            if (which != null && which.fields.length > 0) { add(caseText(which), commentOf(owner.module.source.text, which.name.span.start)); }
            addMethods(owner, name, true, home);
        } else if (!isVariable && scope().isImport(words)) {
            addVisible("${words}.${name}", home);
        } else if (type != null && isKnown) {
            let symbol = underlying(type).symbol;
            if (symbol != null) { addMethods(symbol, name, false, home); }
            if (found.length == 0) { addExtra(underlying(type), name); }
            if (found.length == 0) { addBuiltin(homeOf(type), name, type); }
            if (isRange(underlying(type)) && readsRow(name)) {      // (1..4).max() lit ses valeurs comme un tableau
                let types = analysis!.program.types;
                addBuiltin(Home.List, name, types.list(stepOf(underlying(type), types)));
            }
        }
    }

    method addName(at: int) {
        let name = tokens[at].text;
        let watch = observe(tokens[at].span().end());
        let isFunction = (v: Variable) => v.type.shape is Function;
        if (watch.scope.any(v => v.name == name && isFunction(v))) { return; }      // elle cache les méthodes de ce nom
        let home = home(at);
        if (home != null) {
            for (let c in analysis!.program.lineOf(home)) { addMethods(c, name, true, home); }
            addMethods(home, name, false, home);
        }
        let host = analysis!.names().addedAt(at)?.host;
        if (host != null) {       // une méthode ajoutée s'écrit comme dans ce type
            if (host.symbol != null) { for (let c in host.symbol!.line()) { addMethods(c, name, true, null); addMethods(c, name, false, null); } }
            if (found.length == 0) { addExtra(host, name); }
            if (found.length == 0) { addBuiltin(homeOf(host), name, host); }
        }
        let own = found.length;
        addVisible(name, home);
        if (found.length == own) { addBuiltin(Home.Global, name, null); }
        // Dans une classe, celles d'ailleurs ne servent que si aucune des siennes n'attend autant d'arguments.
        for (let i in found.length - 1..own by -1) {
            if (own > 0 && found.slice(0, own).any(u => u.params.length == found[i].params.length)) { found.removeAt(i); }
        }
    }

    // Celles que des fichiers ajoutent à ce type.
    method addExtra(type: Type, name: string) {
        let extra = Added { program: analysis!.program };
        for (let m in scope().added) { if (m.decl.name.text == name && extra.fits(m.host!, type)) { add(m); } }
    }

    // Ce que ce nom désigne en dehors des types.
    method addVisible(name: string, home: TypeSymbol?) {
        for (let m in scope().methodsCalled(name)) { add(m); }
        let type = scope().findType(name);
        if (type != null) { addConstructors(type, home); }
    }

    method addConstructors(type: TypeSymbol, home: TypeSymbol?) {
        for (let m in type.constructors) {
            if (isSeen(analysis!.program, home, type, m.decl.isPrivate, m.decl.isProtected)) { add(m); }
        }
    }

    method addMethods(owner: TypeSymbol, name: string, isStatic: bool, home: TypeSymbol?) {
        for (let m in owner.callable()) {
            let isVisible = isSeen(analysis!.program, home, m.owner ?? owner, m.decl.isPrivate, m.decl.isProtected);
            if (m.decl.name.text == name && m.decl.isStatic == isStatic && isVisible) { add(m); }
        }
    }

    method addBuiltin(home: Home?, name: string, type: Type?) {
        let known = builtins().find(b => home != null && b.home == home! && b.name == name);
        if (known != null && known.usage.contains("(")) { add(usageText(known, type), known.help); }
    }

    // Dans un corps générique, x.nom(...) dépend du type choisi pour x : ce qu'en disent les appels déjà complets.
    method addKnown(at: int) {
        analysis = analyseFile(path, text, workspace.openFiles, null);
        let names = analysis!.names();
        if (!names.isSure(at)) { return; }
        for (let thing in names.thingsAt(at)) { if (thing is Method(target)) { add(target); } }
    }

    // Une valeur que l'on appelle : une fonction x => ...
    method addFunction(last: int, name: string) {
        let type = observe(tokens[last].span().end()).type ?? return;
        if (type.shape is Function) { add(if (name != "") "${name}: ${typeName(type)}" else typeName(type), ""); }
    }

    // --- Les montrer ---

    method add(m: MethodSymbol) {
        analysis!.program.signAll([m]);
        let text = methodText(m);
        let shown = if (m.decl.isConstructor) text.replaceFirst("constructor", m.name()) else text;
        add(shown, commentOf(m.module.source.text, m.decl.name.span.start));
    }

    method add(text: string, help: string) {
        if (!found.any(u => u.text == text)) { found.push(Usage { text: text, params: paramsIn(text), help: help }); }
    }
}

// Les paramètres de aire(a: int, b: int), ou ceux d'un type de fonction : f: (int, int) => bool.
private method(Span[]) paramsIn(text: string) {
    let from = if (text.endsWith(")")) startOfLast(text) else text.indexOf('(') ?? text.length;
    let params: Span[] = [];
    var depth = 0;
    var start = from + 1;
    for (let i in from..<text.length) {
        let c = text[i];
        let isArrow = c == '>' && text[i - 1] == '=';
        if (c is '(' or '[' or '<') { depth++; }
        if (c == ')' || c == ']' || c == '>' && !isArrow) { depth--; }
        if (depth == 0 || depth == 1 && c == ',') {
            while (start < i && text[start] == ' ') { start++; }
            if (i > start) { params.push(Span { start: start, length: i - start }); }
            start = i + 1;
        }
        if (depth == 0) { break; }
    }
    return params;
}

// La parenthèse qu'ouvre la dernière.
private method(int) startOfLast(text: string) {
    var depth = 0;
    for (let i in text.length - 1..0 by -1) {
        if (text[i] == ')') { depth++; }
        if (text[i] == '(') { depth--; }
        if (depth == 0) { return i; }
    }
    return 0;
}

test "sépare les paramètres" {
    let params = (text: string) => paramsIn(text).map(p => text.substring(p.start, p.end()));
    check(params("method(int) somme(a: int, b: int[string])") == ["a: int", "b: int[string]"]);
    check(params("method f(g: (int, int) => bool, p: Pile<int, char>)") == ["g: (int, int) => bool", "p: Pile<int, char>"]);
    check(params("f: (int, (char) => int) => bool") == ["int", "(char) => int"]);
    check(params("method stop()") == []);
}

// Ce qui s'affiche quand le curseur est en « | » : la meilleure méthode, avec le paramètre à écrire entre crochets.
private method(string) shown(text: string) {
    let at = text.indexOf("|")!;
    let help = helpAt(Workspace { }, "jeu.gp", text.replaceFirst("|", ""), at) ?? return "";
    let best = help.usages[help.best];
    if (help.param >= best.params.length) { return best.text; }
    let p = best.params[help.param];
    return "${best.text.substring(0, p.start)}[${best.text.substring(p.start, p.end())}]${best.text.substring(p.end())}";
}

private let PROGRAM = """
    class Chat {
        let nom: string;
        constructor(nom: string, age: int) { this.nom = nom; }
        method dort(heures: int) { }
        method dort(heures: int, lieu: string) { TROU }
        static method(Chat) cree(nom: string) { return Chat(nom, 1); }
    }
    enum Forme { Rond(rayon: int), Vide }
    method(int) aire(l: int, h: int) { return l * h; }
    """;

test "montre les paramètres pendant l'appel" {
    let main = (text: string) => shown("${PROGRAM.replace("TROU", "")}method main() { let c = Chat(\"Z\", 2); ${text}\n}\n");
    check(main("aire(|") == "method(int) aire([l: int], h: int)");
    check(main("println(aire(1, |));") == "method(int) aire(l: int, [h: int])");
    check(main("aire((1 + |), 2);") == "method(int) aire([l: int], h: int)");
    check(main("aire([1, 2].length, |);") == "method(int) aire(l: int, [h: int])");
    check(main("aire([1, 2, |].length, 3);") == "method(int) aire([l: int], h: int)");
    check(main("println(aire([1, 2].length + |, 3));") == "method(int) aire([l: int], h: int)");
    check(main("Chat(\"a, b\", |)") == "Chat(nom: string, [age: int])");
    check(main("c.dort(|);") == "method dort([heures: int])");
    check(main("c.dort(1, |);") == "method dort(heures: int, [lieu: string])");
    check(main("Chat.cree(|)") == "static method(Chat) cree([nom: string])");
    check(main("let f = Forme.Rond(|);") == "Rond([rayon: int])");
    check(main("println(|)").startsWith("method println(["));
    check(main("let g = (a: int, b: int) => a + b; g(1, |);") == "g: (int, [int]) => int");
    let inside = (text: string) => shown("method(int) max(l: int) { return l; }\nclass Boite { method(int) max() { return 1; } method aire(x: int) { } method f() { ${text} } }\n"
        + "method(int) aire(l: int) { return l; }\nmethod(int) aire(l: int, h: int) { return l * h; }\nmethod main() { }");
    check(inside("aire(|);") == "method aire([x: int])" && inside("aire(1, |);") == "method(int) aire(l: int, [h: int])");
    check(inside("max(|);") == "method(int) max()" && inside("max(1|);") == "method(int) max()");
    check(main("[3, 1].contains(|)").contains("["));
    check(main("(1..4).any(|)") == main("[1].any(|)") && main("(1..4).any(|)") != "");
    check(main("if (|) { }") == "");
    check(main("aire(1, 2);|") == "");
    check(main("let t = [1, |];") == "");
    check(main("inconnu(|)") == "");
    check(shown(PROGRAM.replace("TROU", "dort(|") + "method main() { }") == "method dort([heures: int])");
    check(shown(PROGRAM.replace("TROU", "") + "method autre(|) { }") == "");
    let added = (body: string, text: string) => shown("${PROGRAM.replace("TROU", "")}method Chat.mange(quoi: string) { ${body} }\nmethod(T) T[].tire<T>(n: int) { return this[n]; }\n"
        + "method main() { let c = Chat(\"Z\", 2); ${text}\n}\n");
    check(added("", "c.mange(|);") == "method Chat.mange([quoi: string])");
    check(added("", "[2].tire(|);").contains("[n: int]"));
    check(added("dort(1, |)", "") == "method dort(heures: int, [lieu: string])");
    check(added("mange(|)", "") == "method Chat.mange([quoi: string])");
    check(added("this.mange(|)", "") == "method Chat.mange([quoi: string])");
}
