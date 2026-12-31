// Ce qu'un éditeur propose pendant la frappe : les membres après un point, les champs d'un objet, les cas d'un match, ou
// les noms que l'on peut utiliser là.
import added;
import analysis;
import ast;
import builtins;
import calls;
import checker;
import conversions;
import declarations;
import imports;
import lexer;
import lookup;
import modules;
import names;
import outline;
import source;
import token;
import type;
import typed;
import workspace;

enum Sort { Method, Function, Field, Variable, Constant, Case, Class, Struct, Enum, Interface, Type, Keyword, File, Package }

struct Suggestion {
    label: string;
    sort: Sort;
    detail: string;     // du Gallop : son type, ou sa déclaration
    help: string;
    insert: string;     // ce qui s'écrit ; $0 y marque la place du curseur
    rank: int;          // les plus proches d'abord
    needed: string?;    // ce qu'il faut importer pour s'en servir
}

// Écrit à la place du nom qui manque, pour que le compilateur en attende un.
private let MARKER = "nom";

private let STATEMENT_WORDS = ["let", "var", "if", "else", "for", "while", "match", "return", "break",
    "continue", "try", "catch", "finally", "throw", "true", "false", "null", "this", "super", "in", "by", "with", "is", "or", "int", "double", "string"];
private let SIZED_WORDS = ["int8", "int16", "int32", "int64", "uint8", "uint16", "uint32"];     // dans le bloc d'une bibliothèque
private let OTHER_WORDS: string[25] = ["bool", "char", "float", "void", "method", "class", "struct", "enum", "interface",
    "exception", "extends", "implements", "constructor", "destructor", "private", "protected", "public", "static", "abstract", "override",
    "weak", "import", "test", "extern", "as"];

method(Suggestion[]) complete(workspace: Workspace, path: string, text: string, offset: int) {
    var start = offset;
    while (start > 0 && isInName(text[start - 1])) { start--; }
    var end = offset;
    while (end < text.length && isInName(text[end])) { end++; }
    let isMissing = start == end;
    let edited = if (isMissing) text.substring(0, start) + MARKER + text.substring(start) else text;
    if (isMissing) { end += MARKER.length; }

    let tokens = Lexer(Source { path: path, text: edited }).run();
    let here = tokens.find(t => t.start == start);
    if (here == null || here.text == "" || here.kind == Kind.StringText) { return []; } // un texte, un commentaire, un nombre
    let completer = Completer {
        path: path, text: edited, workspace: workspace, tokens: tokens, at: tokens.indexOf(here)!, end: end
    };
    completer.run();
    return completer.found;
}

private class Completer {
    let path: string;
    let text: string;
    let workspace: Workspace;
    let tokens: Token[];
    let at: int;            // le rang du nom à compléter
    let end: int;           // là où il finit
    let found: Suggestion[] = [];

    method(Kind) kindAt(i: int) { return if (i >= 0) tokens[i].kind else Kind.End; }

    method run() {
        if (isInImport()) { addFiles(); return; }
        match (kindAt(at - 1)) {
            Dot, QuestionDot => { if (at > 1 && !isAdding()) { addMembers(); } }
            // On invente ici un nom.
            Let, Var, Method, Class, Struct, Enum, Interface, Exception, Constructor, Destructor => {}
            else => {
                let open = openBrace();
                if (!addTested() && (open == null || !addFields(open) && !addCases(open))) { addNames(); }
            }
        }
    }

    // Analyse le fichier en observant l'expression qui finit là.
    method(Watch) observe(end: int) {
        let watch = Watch { end: end };
        analysis = analyseFile(path, text, workspace.openFiles, watch);
        return watch;
    }
    var analysis: Analysis? = null;
    method(Scope) scope() { return analysis!.program.scopes[0]; }

    // Le type dont on écrit un membre.
    method(TypeSymbol?) home() { return analysis!.names().ownerAt(at, false); }

    method add(label: string, sort: Sort, detail: string, help: string, rank: int) {
        add(label, sort, detail, help, label, rank);
    }

    method add(label: string, sort: Sort, detail: string, help: string, insert: string, rank: int) {
        // Une surcharge, un nom qu'un autre cache, ou celui qui manque dans un programme incomplet.
        if (label == MISSING_NAME || found.any(s => s.label == label)) { return; }
        found.push(Suggestion { label: label, sort: sort, detail: detail, help: help, insert: insert, rank: rank });
    }

    // --- Fichiers à importer ---

    // import outils.| : est-on dans un import ?
    method(bool) isInImport() {
        var i = at - 1;
        while (kindAt(i) == Kind.Dot && kindAt(i - 1) == Kind.Name) { i -= 2; }
        return kindAt(i) == Kind.Import;
    }

    // Les imports de ce fichier, sauf celui que l'on écrit.
    method(string[]) otherImports() {
        let own = tokens.slice(0, at).filter(t => t.kind == Kind.Import).length - 1;
        let others: string[] = [];
        for (let i, name in importsOf(tokens)) { if (i != own) { others.push(name); } }
        return others;
    }

    method addFiles() {
        let start = if (kindAt(at - 1) == Kind.Dot) wordsAt(tokens, at - 2) + "." else "";
        let end = if (kindAt(at + 1) is Semicolon or Dot) "" else ";";
        for (let f in importables(workspace, path, otherImports())) {
            if (f.own == "" || !f.own.startsWith(start)) { continue; }
            let label = f.own.substring(start.length);
            let isProgram = workspace.file(f.path)?.outline()?.any(i => i.name == "main" && i.entry == Entry.Function) ?? false;
            add(label, if (f.isPackage) Sort.Package else Sort.File, "", f.path, label + end, if (isProgram) 1 else 0);
        }
    }

    // Les fichiers dont on peut proposer les noms.
    private method(Importable[]) others() { return importables(workspace, path, importsOf(tokens)).filter(f => !f.isInner); }

    // Ce que déclarent les fichiers que l'on n'importe pas encore. Le choisir écrit aussi l'import. `isPattern` : dans un match, où
    // seule une classe ou une interface convient.
    method addOffers(isPattern: bool) {
        for (let o in offers(workspace, others())) {
            let i = o.item;
            let sort = match (i.entry) {
                Class => Sort.Class; Struct => Sort.Struct; Enum => Sort.Enum; Interface => Sort.Interface;
                Function => Sort.Function; else => Sort.Constant;
            };
            if (i.host == "" && (!isPattern || sort is Class or Interface)) { addOffer(o, sort); }
        }
    }

    method addOffer(o: Offer, sort: Sort) {
        let i = o.item;
        if (i.name == MISSING_NAME || found.any(s => s.label == i.name && s.needed == null)) { return; }
        let isCall = i.entry is Function or Method;
        let text = workspace.file(o.file.path)?.text ?? "";
        found.push(Suggestion {
            label: i.name, sort: sort, detail: headerIn(text, i), help: commentOf(text, i.nameSpan.start),
            insert: called(i.name, isCall && i.detail != "()", isCall), rank: 5, needed: o.file.name
        });
    }

    // La déclaration, jusqu'à son corps : method(int) double(x: int)
    method(string) headerIn(text: string, i: Item) {
        let whole = text.substring(i.span.start, min(i.span.end(), text.length));
        let cut = if (i.entry == Entry.Constant) whole.indexOf(";") else whole.indexOf("{");
        return whole.substring(0, cut ?? whole.length).split('\n').map(line => line.trim()).join(" ").trim();
    }

    // --- Après un point ---

    // method(string) DateTime.| : on invente ici un nom.
    method(bool) isAdding() {
        var i = at - 2;
        while (i > 0) {
            match (tokens[i].kind) {
                Name, Dot, Less, Greater, Comma, LeftBracket, RightBracket, Integer, IntType, FloatType, DoubleType, BoolType, CharType, StringType => i--;
                else => { break; }
            }
        }
        if (kindAt(i) == Kind.RightParen) {     // le type qu'elle renvoie
            var depth = 0;
            while (i > 0) {
                if (tokens[i].kind == Kind.RightParen) { depth++; }
                if (tokens[i].kind == Kind.LeftParen) { depth--; }
                i--;
                if (depth == 0) { break; }
            }
        }
        return kindAt(i) == Kind.Method;
    }

    method addMembers() {
        if (kindAt(at - 2) == Kind.Super) {
            observe(end);
            let parent = home()?.parent;
            if (parent != null) { addMethods(parent, home()); }
            return;
        }
        let base = typeStart(tokens, at - 2);           // Pile, dans Pile<int>.
        let words = wordsAt(tokens, base);      // ou cartes.Pile
        let watch = observe(tokens[at - 2].span().end());
        let type = watch.type;
        let isKnown = type != null && type != analysis!.program.types.error;
        let isVariable = isKnown || watch.scope.any(v => v.name == words.split('.')[0]);
        let owner = if (isVariable) null else scope().findType(words);
        if (owner != null) { addStatics(owner, home()); }
        else if (!isVariable && scope().isImport(words)) { addDeclared(m => scope().want("${words}.").from!.contains(m.rank), 0); }
        else if (type != null && isKnown) { addMembers(underlying(type), home()); }
    }

    method(bool) sees(owner: TypeSymbol, isPrivate: bool, isProtected: bool, home: TypeSymbol?) {
        return isSeen(analysis!.program, home, owner, isPrivate, isProtected);
    }

    method addStatics(owner: TypeSymbol, home: TypeSymbol?) {
        for (let c in owner.cases) { addCase(c, owner, 0); }
        for (let c in owner.statics) { if (sees(owner, c.decl.isPrivate, c.decl.isProtected, home)) { addConstant(c, 1); } }
        for (let m in owner.methods) {
            if (m.decl.isStatic && sees(owner, m.decl.isPrivate, m.decl.isProtected, home)) { addMethod(m, Sort.Method, 2); }
        }
    }

    method addMembers(type: Type, home: TypeSymbol?) {
        let owner = type.symbol;
        if (owner != null) {
            for (let f in owner.fields) {
                if (sees(f.owner ?? owner, f.decl.isPrivate, f.decl.isProtected, home)) { addField(f, f.owner ?? owner, 0); }
            }
            addMethods(owner, home);
        }
        let known = homeOf(type);
        if (known != null) { for (let b in builtins()) { if (b.home == known && suits(b, type)) { addBuiltin(b, type, 1); } } }
        if (isRange(type)) {
            let row = analysis!.program.types.list(stepOf(type, analysis!.program.types));
            for (let b in builtins()) { if (b.home == Home.List && readsRow(b.name) && suits(b, row)) { addBuiltin(b, row, 1); } }
        }
        let extra = Added { program: analysis!.program };
        for (let m in scope().added) { if (extra.fits(m.host!, type)) { addMethod(m, Sort.Method, 1); } }
        for (let o in offers(workspace, others())) { if (o.suits(type)) { addOffer(o, Sort.Method); } }
    }

    method addMethods(owner: TypeSymbol, home: TypeSymbol?) {
        for (let m in owner.callable()) {
            if (m.decl.name.text.startsWith("gp_")) { continue; }       // pour le langage lui-même
            let isSeen = sees(m.owner ?? owner, m.decl.isPrivate, m.decl.isProtected, home);
            if (!m.decl.isStatic && isSeen) { addMethod(m, Sort.Method, 1); }
        }
    }

    // Une méthode intégrée des tableaux ne convient pas toujours : sum additionne des nombres, push change la longueur.
    method(bool) suits(b: Builtin, type: Type) {
        if (b.home == Home.Number && isBitMethod(b.name)) { return isInt(underlying(type)); }
        if (b.home != Home.List) { return true; }
        let element = elementOf(type);
        if (isByteMethod(b.name) && !isInt(element)) { return false; }
        if (sizeOf(type) != null && (listMethod(b.name)?.isResizing ?? false)) { return false; }
        return match (b.name) {
            "sum", "min", "max" => isNumeric(element);
            "join" => element == analysis!.program.types.stringType;
            "flatten" => isRow(element);
            else => true;
        };
    }

    // --- Entre accolades ---

    // Le rang de l'accolade ouvrante qui entoure le nom, si rien d'autre n'est ouvert entre les deux.
    method(int?) openBrace() {
        var depth = 0;
        for (let i in at - 1..0 by -1) {
            match (tokens[i].kind) {
                RightBrace, RightParen, RightBracket, StringEnd, InsertEnd => depth++;
                LeftBrace, LeftParen, LeftBracket, StringStart, InsertStart => {
                    if (depth == 0) { return if (tokens[i].kind == Kind.LeftBrace) i else null; }
                    depth--;
                }
                else => {}
            }
        }
        return null;
    }

    // Player { name: ..., | } : les champs qui n'ont pas encore de valeur. false si ce n'est pas un objet.
    method(bool) addFields(open: int) {
        let isFirst = at - 1 == open || kindAt(at - 1) == Kind.Comma;
        if (isFirst && open > 1 && tokens[open - 1].text == "with") {      // p with { | }
            let type = observe(tokens[open - 2].span().end()).type;
            let owner = if (type != null) underlying(type).symbol else null;
            if (owner != null && !owner.isEnum() && !owner.isInterface()) { addFields(owner, open); return true; }
        }
        let start = typeStart(tokens, open - 1);
        if (!isFirst || kindAt(start) != Kind.Name) { return false; }
        match (kindAt(start - 1)) {
            Class, Struct, Enum, Interface, Exception, Extends, Implements => return false;
            else => {}
        }
        observe(end);
        let owner = scope().findType(wordsAt(tokens, start));
        if (owner == null || owner.isEnum() || owner.isInterface()) { return false; }
        addFields(owner, open);
        return true;
    }

    method addFields(owner: TypeSymbol, open: int) {
        for (let f in owner.fields) {
            let name = f.decl.name.text;
            if (sees(f.owner ?? owner, f.decl.isPrivate, f.decl.isProtected, home()) && !givesField(open, name)) {
                add(name, Sort.Field, fieldText(f), commentFor(owner, f.decl.name), "${name}: $0", 0);
            }
        }
    }

    method(bool) givesField(open: int, name: string) {
        for (let i in open + 1..<at) { if (tokens[i].text == name && kindAt(i + 1) == Kind.Colon) { return true; } }
        return false;
    }

    // match (x) { ...; | } : les cas de cet enum qui restent, ou les classes plus précises que ce type. false si ce n'est pas un
    // match, ou si l'on ne se trouve pas au début d'un cas.
    method(bool) addCases(open: int) {
        match (kindAt(at - 1)) { LeftBrace, Semicolon, RightBrace, Comma => {} else => return false; }
        if (kindAt(open - 1) != Kind.RightParen) { return false; }
        var depth = 0;
        var i = open - 1;
        while (i > 0) {
            if (kindAt(i) == Kind.RightParen) { depth++; }
            if (kindAt(i) == Kind.LeftParen) { depth--; }
            if (depth == 0) { break; }
            i--;
        }
        return kindAt(i - 1) == Kind.Match && addPatterns(tokens[open - 2].span().end(), patternsBetween(open, at), true);
    }

    // x is | et x is Rond or | : les mêmes, sans « else ».
    method(bool) addTested() {
        let done: string[] = [];
        var i = at - 1;
        while (i > 1 && kindAt(i) == Kind.Name && tokens[i].text == "or") {        // on revient jusqu'à « is »
            i--;
            while (i > 1 && kindAt(i) is Name or Dot or Null && tokens[i].text != "is" && tokens[i].text != "or") { done.push(tokens[i].text); i--; }
        }
        if (i < 1 || kindAt(i) != Kind.Name || tokens[i].text != "is") { return false; }
        match (kindAt(i - 1)) { Name, This, RightParen, RightBracket, Bang => {} else => return false; }
        return addPatterns(tokens[i - 1].span().end(), done, false);
    }

    // Les motifs qui conviennent à la valeur dont l'expression finit là ; false s'ils ne se devinent pas.
    method(bool) addPatterns(end: int, done: string[], hasElse: bool) {
        let type = observe(end).type;
        let owner = if (type != null) underlying(type).symbol else null;
        if (owner == null) { return false; }
        for (let c in owner.cases) { if (!done.contains(c.name.text)) { addCase(c, owner, 0); } }
        for (let t in scope().types) {
            let isPossible = t != owner && (t.isKindOf(owner) || owner.isInterface() && t.isInterface());
            if (isPossible && !done.contains(t.name())) { addType(t, if (t.isInterface()) 1 else 0); }
        }
        if (type != null && isNullable(type)) { add("null", Sort.Keyword, "", "", 1); }
        if (hasElse) { add("else", Sort.Keyword, "", "", 1); }
        if (!owner.isEnum()) { addOffers(true); }
        return true;
    }

    // Les noms écrits dans les motifs, avant leur « => », entre l'accolade d'un match et ce jeton.
    method(string[]) patternsBetween(open: int, close: int) {
        let names: string[] = [];
        var depth = 0;
        var isPattern = true;
        for (let i in open + 1..<close) {
            match (tokens[i].kind) {
                LeftBrace, LeftParen => depth++;
                RightParen => depth--;
                RightBrace => { depth--; if (depth == 0) { isPattern = true; } }
                Semicolon => { if (depth == 0) { isPattern = true; } }
                Arrow => { if (depth == 0) { isPattern = false; } }
                Name => { if (depth == 0 && isPattern) { names.push(tokens[i].text); } }
                else => {}
            }
        }
        return names;
    }

    // --- Ailleurs ---

    method addNames() {
        let watch = observe(end);
        for (let i in watch.scope.length - 1..0 by -1) {
            let v = watch.scope[i];
            if (v.isKnown) { continue; }
            add(v.name, Sort.Variable, variableText(v), "", 0);
        }
        let home = home();
        if (home != null) {
            if (!watch.isInStatic) { addMembers(home.type, home); }
            for (let c in analysis!.program.lineOf(home)) { addStatics(c, home); }
        }
        let host = analysis!.names().addedAt(at)?.host;
        if (host != null) {         // une méthode ajoutée s'écrit comme dans ce type
            addMembers(host, null);
            if (host.symbol != null) { for (let c in analysis!.program.lineOf(host.symbol!)) { addStatics(c, null); } }
        }
        for (let o in analysis!.names().openNames(at)) { add(o.name.text, Sort.Type, "type à choisir de ${o.owner}", "", 1); }
        addDeclared(m => true, 2);
        for (let b in builtins()) { if (b.home == Home.Global) { addBuiltin(b, null, 3); } }
        for (let word in STATEMENT_WORDS) { add(word, Sort.Keyword, "", "", 4); }
        if (isInCase()) { add("give", Sort.Keyword, "", "", 4); }
        if (watch.start < 0) {
            for (let word in OTHER_WORDS) { add(word, Sort.Keyword, "", "", 4); }
            if (analysis!.module().tree.externs.any(e => e.isShared())) { for (let word in SIZED_WORDS) { add(word, Sort.Keyword, "", "", 4); } }
        }
        addOffers(false);
    }

    // Dans un bloc qui suit « => » : celui d'un cas, ou d'une fonction.
    private method(bool) isInCase() {
        var closed = 0;
        for (let i in at - 1..0 by -1) {
            if (kindAt(i) == Kind.RightBrace) { closed++; }
            if (kindAt(i) != Kind.LeftBrace) { continue; }
            if (closed > 0) { closed--; } else if (kindAt(i - 1) == Kind.Arrow) { return true; }
        }
        return false;
    }

    // Ce que déclarent en dehors des types ceux des fichiers visibles qui conviennent.
    method addDeclared(suits: (Module) => bool, rank: int) {
        let visible = scope();
        for (let c in visible.constants) { if (suits(c.module)) { addConstant(c, rank); } }
        for (let m in visible.methods) { if (m.decl.name.text != "main" && suits(m.module)) { addMethod(m, Sort.Function, rank); } }
        for (let t in visible.types) { if (suits(t.module)) { addType(t, rank); } }
    }

    // --- Une proposition ---

    method addField(f: FieldSymbol, owner: TypeSymbol, rank: int) {
        add(f.decl.name.text, Sort.Field, fieldText(f), commentFor(owner, f.decl.name), rank);
    }

    method addConstant(c: ConstantSymbol, rank: int) {
        add(c.name(), Sort.Constant, constantText(c), commentOf(c.module.source.text, c.decl.name.span.start), rank);
    }

    method addType(t: TypeSymbol, rank: int) {
        analysis!.program.signAll(t.methods);
        let sort = match (t.decl.kind) {
            Class => Sort.Class;
            Struct, Exception => Sort.Struct;
            Enum => Sort.Enum;
            Interface => Sort.Interface;
            Foreign => Sort.Class;
        };
        add(t.name(), sort, typeText(t), commentFor(t, t.decl.name), rank);
    }

    // Rond(rayon) : un cas avec ses données, à remplir après un point, ou à nommer dans un match.
    method addCase(c: CaseSymbol, owner: TypeSymbol, rank: int) {
        let insert = called(c.name.text, c.fields.length > 0, false);
        add(c.name.text, Sort.Case, caseText(c), commentFor(owner, c.name), insert, rank);
    }

    method addMethod(m: MethodSymbol, sort: Sort, rank: int) {
        analysis!.program.signAll([m]);
        let name = m.decl.name;
        let help = commentOf(m.module.source.text, name.span.start);
        add(name.text, sort, methodText(m), help, called(name.text, m.params.length > 0, true), rank);
    }

    method addBuiltin(b: Builtin, type: Type?, rank: int) {
        let isCall = b.usage.startsWith("method");
        let sort = if (isCall) (if (b.home == Home.Global) Sort.Function else Sort.Method)
            else if (b.home == Home.Global) Sort.Constant else Sort.Field;
        add(b.name, sort, usageText(b, type), b.help, called(b.name, isCall && !b.usage.endsWith("()"), isCall), rank);
    }

    method(string) commentFor(owner: TypeSymbol, name: Name) { return commentOf(owner.module.source.text, name.span.start); }

    // Le nom, avec ses parenthèses si elles ne sont pas déjà écrites. Le curseur se place entre elles s'il y a quelque
    // chose à y mettre.
    method(string) called(name: string, hasArgs: bool, isCall: bool) {
        if (!isCall && !hasArgs || end < text.length && text[end] == '(') { return name; }
        return if (hasArgs) "${name}($0)" else "${name}()";
    }
}

// Ce qui est proposé à la place de « | », avec ce qui s'écrirait.
private method(string[]) proposed(text: string) {
    let at = text.indexOf("|")!;
    let list = complete(Workspace { }, "jeu.gp", text.replaceFirst("|", ""), at);
    list.sortBy(s => s.rank);
    return list.map(s => s.insert);
}

private let TYPES = """
    interface Animal { method(string) cri(); }
    class Chat implements Animal { method(string) cri() { return "miaou"; } }
    enum Forme { Vide, Rond(rayon: double), Carre(cote: double) }
    struct Point { x: int; y: int; method(int) somme() { return x + y; } }
    class Joueur {
        let nom: string;
        private var secret: int = 0;
        static var total: int = 0;
        method ajoute(points: int) { let double2 = 2 * points; TROU }
        static method(Joueur) nouveau(nom: string) { total++; return Joueur { nom: nom }; }
    }

    """;

private method(string) typesWith(text: string) { return TYPES.replace("TROU", text); }
private method(string) mainWith(text: string) { return "${typesWith("")}method main() { ${text}\n    println(1);\n}\n"; }

test "propose les membres après un point" {
    check(proposed(mainWith("let p = Point { x: 1, y: 2 }; p.|")) == ["x", "y", "somme()"]);
    check(proposed(mainWith("let p = Point { x: 1, y: 2 }; println(p.so|)")) == ["x", "y", "somme()"]);
    check(proposed(mainWith("let p = [Point { x: 1, y: 2 }]; p[0].|;")) == ["x", "y", "somme()"]);
    check(proposed(mainWith("let j: Joueur? = null; j?.|")) == ["nom", "ajoute($0)"]);
    check(proposed(typesWith("this.|")) == ["nom", "secret", "ajoute($0)"]);
    let deep = "struct P { x: int; y: int; } class C { var p: P = P { x: 1, y: 2 }; var c: C? = null; let t: P[] = []; }\nmethod f(c: C?) { ";
    for (let start in ["c?.p.|", "c?.c?.p.|;", "println(c?.p.| ?? 0);", "c?.p.| = 3;", "c?.t[0].|", "if (c?.p.| == 3) { }"]) {
        check(proposed("${deep}${start} }") == ["x", "y"]);
    }
    check(proposed(mainWith("let t = [Point { x: 1, y: 2 }]; t.map(q => q.|);")) == ["x", "y", "somme()"]);
    check(proposed(mainWith("let p = Point { x: 1, y: 2 }; p.|()")) == ["x", "y", "somme"]);
    check(proposed(mainWith("1 + absent.|")) == []);
    check(proposed("struct S { method a() { } method a(x: int) { } }\nmethod main() { let s = S { }; s.|; }") == ["a()"]);
}

test "continue après une erreur ailleurs" {
    let start = "struct Point { x: int; }\nmethod f() { let mot = ";
    for (let broken in ["\"abc;", "'ab';", "12abc;", "(;", "absent;"]) {
        check(proposed("${start}${broken} }\nmethod g(p: Point) { p.|; }") == ["x"]);
    }
}

test "propose ce qui convient à un tableau" {
    let words = proposed(mainWith("[\"a\"].|"));
    check(words.contains("push($0)") && words.contains("join($0)") && words.contains("sort()") && words.contains("length"));
    check(!words.contains("sum()"));
    let numbers = proposed(mainWith("let t: int[3] = [1, 2, 3]; t.|"));
    check(numbers.contains("sum()") && !numbers.contains("join($0)") && !numbers.contains("push($0)"));
    check(proposed(mainWith("\"a,b\".split(',').|")).contains("join($0)"));
}

test "propose les membres d'un type" {
    check(proposed(mainWith("let f = Forme.|")) == ["Vide", "Rond($0)", "Carre($0)"]);
    check(proposed(mainWith("Joueur.|")) == ["total", "nouveau($0)"]);
}

test "propose les champs qui restent" {
    check(proposed(mainWith("let p = Point { | };")) == ["x: $0", "y: $0"]);
    check(proposed(mainWith("let p = Point { x: 1, | };")) == ["y: $0"]);
    check(proposed(mainWith("let j = Joueur { |")) == ["nom: $0"]);
    check(proposed(mainWith("let n = 1; let p = Point { x: |")).contains("n"));
}

test "propose les cas qui restent" {
    let shape = "let f = Forme.Vide; match (f) { ";
    check(proposed(mainWith(shape + "| }")) == ["Vide", "Rond($0)", "Carre($0)", "else"]);
    check(proposed(mainWith(shape + "Rond(r) => println(r); | }")) == ["Vide", "Carre($0)", "else"]);
    check(proposed(mainWith(shape + "Vide => Forme.Rond(1); | }")) == ["Rond($0)", "Carre($0)", "else"]);
    check(proposed(mainWith("let a: Animal? = null; match (a) { | }")) == ["Chat", "null", "else"]);
    check(proposed(mainWith(shape + "Vide => pri| }")).contains("println($0)"));
}

test "propose les cas après « is »" {
    let forms = ["Vide", "Rond($0)", "Carre($0)"];
    check(proposed(mainWith("let f = Forme.Vide; if (f is |)")) == forms);
    check(proposed(mainWith("let f = Forme.Vide; let b = f is Ca|;")) == forms);
    check(proposed(mainWith("let a: Animal? = null; if (a is |) { }")) == ["Chat", "null"]);
    check(proposed(mainWith("let n = 1; let b = n is |;")).contains("n"));
    check(proposed(mainWith("let is = 1; println(is |);")).contains("println($0)"));
    check(proposed(mainWith("let f = Forme.Vide; if (f is Rond(rayon) && ra|) { }")).contains("rayon"));
    check(proposed(mainWith("let f = Forme.Vide; if (f is Rond(rayon)) { ra| }")).contains("rayon"));
    check(!proposed(mainWith("let f = Forme.Vide; if (f is Rond(rayon)) { } ra|")).contains("rayon"));
}

test "propose les noms visibles" {
    let names = proposed(typesWith("|"));
    for (let name in ["points", "double2", "secret", "total", "ajoute($0)", "nouveau($0)", "Point", "println($0)", "let"]) {
        check(names.contains(name));
    }
    check(!names.contains("main()") && !names.contains("method"));
    let inside = proposed(mainWith("let a = 1; if (a > 0) { let b = 2; } |"));
    check(inside[0] == "a" && !inside.contains("b") && !inside.contains("secret"));
    check(proposed(mainWith("let a = \"\${|}\";")).contains("Point"));
    check(proposed("|").contains("method"));
    check(proposed("method f(x: |) { }").contains("string"));
    check(!proposed("method f(x: |) { }").contains("int32"));
    check(proposed("extern \"libz.so.1\" { method(|) crc32(); }").contains("uint32"));
}

test "propose avec des types génériques" {
    let start = """
        class Pile<T> { var t: T[] = []; static let MAX = 3; method empile(x: T) { t.push(x); } }
        struct Paire<A, B> { a: A; b: B; }
        method(T?) premier<T>(t: T[]) { |A return null; }
        method main() { |B }

        """;
    let inFirst = (s: string) => proposed(start.replace("|A", s).replace("|B", ""));
    let inMain = (s: string) => proposed(start.replace("|A", "").replace("|B", s));
    check(inMain("let p = Pile<int> { }; p.|") == ["t", "empile($0)"]);
    check(inMain("Pile<int>.|") == ["MAX"]);
    check(inMain("Pile.|") == ["MAX"]);
    check(inMain("let p = Paire<int, Pile<int>> { a: 1, | };") == ["b: $0"]);
    check(inMain("let p = Paire { | };") == ["a: $0", "b: $0"]);
    check(inMain("let p = Paire { a: Pile<int> { }, b: 2 }; p.a.|") == ["t", "empile($0)"]);
    check(inFirst("|").contains("T") && !inMain("|").contains("T"));
    check(inMain("|").contains("premier($0)"));
}

test "distingue un champ de l'objet qui le contient" {
    let text = "class Sac { private let t: Point = Point { x: 1, y: 2 }; method f() { TROU } }\n";
    check(proposed(TYPES + text.replace("TROU", "t.|")) == ["x", "y", "somme()"]);
    check(proposed(TYPES + text.replace("TROU", "|(1);")).contains("t"));
    check(proposed(TYPES + text.replace("TROU", "let s = Sac { | };")) == ["t: $0"]);
    check(proposed("${TYPES}${text}method main() { let s = Sac { | }; }") == []);
}

test "ne propose rien quand on invente un nom ou que l'on écrit un texte" {
    for (let text in ["let |", "let a = \"b|\";", "let a = 1; // b|", "class |", "method main() { let x| }", "let a = 12|;"]) {
        check(proposed(text) == []);
    }
}

test "propose ce qui convient au type des éléments" {
    let bytes = ["toText()", "intAt($0)", "littleIntAt($0)", "pushInt($0)", "pushLittleInt($0)", "doubleAt($0)", "pushLittleDouble($0)"];
    let after = (value: string) => proposed("method main() { let t = ${value}; t.| }");
    check(bytes.all(b => after("[1]").contains(b)) && !bytes.any(b => after("[\"a\"]").contains(b)));
    let fixed = proposed("method f(t: int[3]) { t.| }");
    check(fixed.contains("intAt($0)") && !fixed.contains("pushInt($0)"));
    check(fixed.contains("littleDoubleAt($0)") && !fixed.contains("pushDouble($0)") && fixed.contains("last()"));
    check(after("1").contains("toHex($0)") && !after("1.5").contains("toHex($0)"));
    check(fixed.contains("map($0)") && !fixed.contains("pushAll($0)") && after("[1]").contains("pushAll($0)"));
    check(after("[[1], [2]]").contains("flatten()") && !after("[1]").contains("flatten()"));
    check(after("[\"a\": 1]").contains("setAll($0)"));
    check(proposed("method f(r: Response) { r.| }").contains("bytes()"));
    check(!proposed("method f(r: Response) { r.| }").any(p => p.startsWith("gp_") || p == "raw"));
}

test "chaque exemple des méthodes intégrées se compile" {
    let folder = createTempFolder()!;
    createFolder("${folder}/images");
    writeFile("${folder}/images/logo.png", "");         // celui de « inside »
    for (let b in builtins()) {
        let text = "${if (b.name == "check") "test \"x\"" else "method main()"} { ${b.example} }";
        let messages = analyseFile("${folder}/jeu.gp", text, [], null).messages.filter(m => m.severity != Severity.Unused);
        check("${b.name} ${messages.map(m => m.text)}" == "${b.name} []");
        check(b.example.contains(b.name) && ["(", ":", "<T>("].any(next => b.usage.contains(b.name + next)));
    }
}

test "propose les méthodes ajoutées à un type" {
    let start = """
        struct Point { x: int; private y: int = 0; method(int) somme() { return x + y; } }
        method(int) Point.triple(n: int) { |A }
        method(string) string.crie() { |B }
        method(T) T[].dernier<T>() { return this[length - 1]; }
        enum Sens { Haut, Bas }
        method main() { let p = Point { x: 1 }; let mot = "a"; |C }

        """;
    let at = (hole: string, text: string) => {
        var full = start;
        for (let other in ["|A", "|B", "|C"]) { full = full.replace(other, if (other == hole) text else ""); }
        return proposed(full);
    };
    check(at("|C", "p.|") == ["x", "somme()", "triple($0)"]);
    check(at("|C", "mot.|").contains("crie()") && !at("|C", "mot.|").contains("dernier()"));
    check(at("|C", "[1].|").contains("dernier()"));
    check(at("|A", "|").slice(0, 5) == ["n", "x", "somme()", "triple($0)", "Point"]);
    check(at("|A", "this.|") == ["x", "somme()", "triple($0)"]);
    check(at("|B", "return |").contains("toUpper()"));
    for (let text in ["method(int) Point.|", "method Point.|() { }", "method(int) Sens.|", "method(Point?) Sens.|() { }", "method(int[string]) int[string].|"]) { check(proposed(start.replace("|A", "").replace("|B", "").replace("|C", "") + text) == []); }

    // Celles d'un fichier que l'on n'importe pas encore.
    let w = Workspace { };
    w.openFiles["/a/dates.gp"] = "// Janvier, février...\nmethod(string) DateTime.mois() { return \"\"; }\nmethod string.mot() { }\nprivate method DateTime.cachee() { }\nmethod libre() { }\nstruct Jour { }\n";
    let text = "method main() { println(now().) }";
    w.openFiles["/a/jeu.gp"] = text;
    let found = complete(w, "/a/jeu.gp", text, text.indexOf(".)")! + 1).filter(s => s.needed != null);
    check(found.map(s => "${s.insert} ${s.needed!} ${s.help} ${s.detail}") == ["mois() dates Janvier, février... method(string) DateTime.mois()"]);
}

test "propose ce qu'une suite sait faire, et ce qu'elle partage avec les tableaux" {
    let found = proposed("method f(r: int..) { r.| }");
    check(found.slice(0, 5) == ["length", "contains($0)", "last()", "toArray()", "toString()"]);
    check(found.contains("map($0)") && found.contains("sum()") && !found.contains("push($0)") && !found.contains("from"));
    check(!proposed("method f(r: char..) { r.| }").contains("sum()"));
}

test "propose les champs d'une copie, et le nom d'une valeur testée" {
    check(proposed(mainWith("let p = Point { x: 1, y: 2 }; let q = p with { | };")) == ["x: $0", "y: $0"]);
    check(proposed(mainWith("let p = [Point { x: 1, y: 2 }]; let q = p[0] with { x: 2, |")) == ["y: $0"]);
    check(proposed(mainWith("let j: Joueur? = null; if (let k = j) { k.| }")) == ["nom", "ajoute($0)"]);
    check(proposed(mainWith("let j: Joueur? = null; if (let k = j && k.|) { }")) == ["nom", "ajoute($0)"]);
    check(proposed(mainWith("if (let |")) == []);
}

test "propose ce qui vient de la classe parente" {
    let start = """
        interface Bruit { method fort(); }
        abstract class Bete {
            let nom: string;
            protected var age: int = 1;
            private var puce: int = 0;
            protected static var total: int = 0;
            constructor(nom: string) { this.nom = nom; }
            abstract method cri();
            protected method dort() { }
            private method cache() { }
        }
        class Chien extends Bete implements Bruit {
            let race: string = "?";
            override method cri() { |A }
            method fort() { }
        }
        class Chat extends Bete { override method cri() { } }
        method main() { let c = Chien("Rex"); let b: Bete = c; |B }

        """;
    let inside = (text: string) => proposed(start.replace("|A", text).replace("|B", ""));
    let outside = (text: string) => proposed(start.replace("|A", "").replace("|B", text));
    check(inside("this.|") == ["nom", "age", "race", "cri()", "fort()", "dort()"]);
    check(inside("super.|") == ["cri()", "dort()"]);
    let names = inside("|");
    for (let name in ["age", "race", "total", "dort()", "super"]) { check(names.contains(name)); }
    check(!names.contains("puce") && !names.contains("cache()"));
    check(outside("c.|") == ["nom", "race", "cri()", "fort()"]);
    check(outside("match (b) { | }") == ["Chien", "Chat", "else"]);
    check(outside("Bete.|") == []);
    check(proposed("|").contains("abstract") && proposed("|").contains("extends") && proposed("|").contains("public"));
}
