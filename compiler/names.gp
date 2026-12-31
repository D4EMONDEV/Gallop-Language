// Ce que désigne chaque nom d'un fichier, pour un éditeur : une variable, un champ, un type...
import analysis;
import ast;
import builtins;
import declarations;
import modules;
import source;
import token;
import type;
import typed;

enum Thing {
    Variable(variable: Variable, type: Type),   // type : celui qu'elle a à cet endroit, sans « ? » après un test
    Field(field: FieldSymbol, owner: TypeSymbol),
    Method(target: MethodSymbol),
    Type(symbol: TypeSymbol),
    Case(which: CaseSymbol, owner: TypeSymbol),
    Constant(symbol: ConstantSymbol),
    Open(open: OpenName),                       // un type à choisir, comme T
    Builtin(builtin: Builtin, type: Type?),     // type : celui de l'objet
    File(module: Module),
}

// Un type à choisir plus tard : T, dans Pile<T>.
struct OpenName {
    name: Name;
    module: Module;
    owner: string;      // Pile<T>, ou le nom de la méthode
}

// Une portion d'un des fichiers du programme.
struct Place {
    module: Module;
    span: Span;
}

// La déclaration d'un type : du jeton de son nom à celui de son accolade fermante.
private struct Extent {
    symbol: TypeSymbol;
    name: int;
    open: int;
    close: int;
}

// Les noms d'un fichier du programme. Chacun se désigne par le rang de son jeton.
class Names {
    let program: Declarations;
    let typed: TypedProgram;
    let module: Module;
    let tokens: Token[];
    private var found: Thing?[] = [];           // par jeton : ce qu'en dit l'arbre du programme
    private let examples: Thing[][int] = [];    // dans un corps générique : ce qu'en disent ses versions
    private var isFilled: bool = false;
    private var isVersion: bool = false;        // c'est une version que l'on parcourt
    private var extents: Extent[]? = null;
    private var open: OpenName[] = [];          // T, U... là où l'on se trouve
    private var own: TypeSymbol? = null;        // le type où l'on se trouve

    constructor(program: Declarations, typed: TypedProgram, module: Module, tokens: Token[]) {
        this.program = program;
        this.typed = typed;
        this.module = module;
        this.tokens = tokens;
    }

    method(Scope) scope() { return program.scopes[module.rank]; }

    // --- Demander ---

    // Ce que désigne ce jeton ; null si l'on n'en sait rien.
    method(Thing?) thingAt(i: int) {
        let things = thingsAt(i);
        return if (things.length > 0) things[0] else null;
    }

    // Dans un corps générique, x.nom() peut désigner une méthode de plusieurs types.
    method(Thing[]) thingsAt(i: int) {
        fill();
        let known = found[i];
        if (known != null) { return [known]; }
        let seen = examples[i];
        if (seen != null) { return seen; }
        let guess = byName(i);
        return if (guess != null) [guess] else [];
    }

    // Près d'une erreur, l'arbre du programme ne dit plus tout : le reste est deviné d'après le nom seul.
    method(bool) isSure(i: int) {
        fill();
        return found[i] != null || examples.contains(i);
    }

    // Le jeton qui commence là, s'il y en a un.
    method(int?) rankAt(start: int) {
        let i = firstFrom(start);
        return if (i < tokens.length && tokens[i].start == start) i else null;
    }

    // Le premier jeton qui commence là ou après.
    method(int) firstFrom(start: int) {
        var low = 0;
        var high = tokens.length;
        while (low < high) {
            let middle = (low + high) / 2;
            if (tokens[middle].start < start) { low = middle + 1; } else { high = middle; }
        }
        return low;
    }

    // --- Remplir ---

    private method fill() {
        if (isFilled) { return; }
        isFilled = true;
        for (let t in tokens) { found.push(null); }
        for (let i, name in module.tree.imports) {
            let rank = if (i < module.imports.length) module.imports[i] else null;
            if (rank == null) { continue; }
            for (var k = firstFrom(name.span.start); tokens[k].start < name.span.end(); k++) { put(k, Thing.File(program.modules[rank])); }
        }
        for (let e in module.tree.externs) {
            let finder = program.finders[e] ?? continue;
            let k = lastOf(e.file.span.start, e.file.text) ?? continue;
            put(k, Thing.Method(finder));
            nameFile(k - 2);
        }
        visitDeclarations();
        visitBodies();
        visitTree();
        isVersion = true;   // on ne sait rien de x.nom() si x est un T : une version dont le programme se sert en donne un exemple
        for (let t in typed.types) { if (t.symbol.template != null) { visit(t); } }
        for (let m in typed.methods) { if (m.symbol.module == module && m.symbol.isVersion) { visit(m); } }
    }

    private method put(i: int?, thing: Thing) {
        if (i == null || tokens[i].kind != Kind.Name && !isRangeType(tokens, i) || found[i] != null) { return; }
        if (!isVersion) { found[i] = thing; return; }
        let seen = examples[i];
        if (seen == null) { examples[i] = [thing]; }
        else if (!seen.any(t => keyOf(t, module) == keyOf(thing, module))) { seen.push(thing); }
    }

    // --- Situer un nom dans une expression ---

    // Le dernier jeton de ce nom dans la suite de noms reliés par des points qui commence l'expression : Point, dans
    // cartes.Point(1, 2).
    private method(int?) headOf(span: Span, name: string) {
        var i = firstFrom(span.start);
        while (tokens[i].kind == Kind.LeftParen) { i++; }
        var last: int? = null;
        while (tokens[i].kind == Kind.Name && tokens[i].start < span.end()) {
            if (tokens[i].text == name) { last = i; }
            let next = afterTypes(i + 1);
            if (tokens[next].kind != Kind.Dot) { break; }
            i = next + 1;
        }
        return last;
    }

    // Ce qui suit <int, string[]>, si ce sont des types choisis ; sinon ce jeton lui-même.
    private method(int) afterTypes(start: int) {
        if (tokens[start].kind != Kind.Less) { return start; }
        var depth = 0;
        for (var i = start; i < tokens.length; i++) {
            match (tokens[i].kind) {
                Less => depth++;
                Greater => { depth--; if (depth == 0) { return i + 1; } }
                Semicolon, LeftBrace, RightBrace, And, Or, Equal, End => return start;
                else => {}
            }
        }
        return start;
    }

    // Le nom écrit après un point, à droite de cette valeur. Sans point, cette valeur est l'objet lui-même, sous-entendu.
    private method(int?) nameAfter(base: Value, span: Span, name: string) {
        var i = firstFrom(base.span.end());
        while (i < tokens.length && tokens[i].kind == Kind.RightParen) { i++; }
        if (i + 1 < tokens.length && tokens[i].kind is Dot or QuestionDot) {
            let next = tokens[i + 1];
            if (next.kind == Kind.Name && next.text == name && next.start < span.end()) { return i + 1; }
        }
        return headOf(span, name);
    }

    // Ce qui précède ce nom, et qui n'est pas une valeur : Joueur dans Joueur.nouveau, ou cartes dans cartes.melange().
    private method qualify(at: int?) {
        if (at == null || at < 2 || tokens[at - 1].kind != Kind.Dot) { return; }
        var i = at - 2;
        if (tokens[i].kind == Kind.Greater) {   // Pile<int>.vide()
            var depth = 0;
            while (i > 0) {
                if (tokens[i].kind == Kind.Greater) { depth++; }
                if (tokens[i].kind == Kind.Less) { depth--; }
                i--;
                if (depth == 0) { break; }
            }
        }
        if (tokens[i].kind != Kind.Name) { return; }
        let words = wordsAt(tokens, i);
        let type = scope().findType(words);
        if (type != null) { put(i, Thing.Type(type)); i -= 2; }
        nameFile(i);
    }

    // Les noms qui finissent là désignent un fichier importé.
    private method nameFile(last: int) {
        if (last < 0 || tokens[last].kind != Kind.Name || tokens[last + 1].kind != Kind.Dot) { return; }
        let words = wordsAt(tokens, last);
        let k = importCalled(words, found[last + 2]);
        if (k == null || openNames(last).any(o => o.name.text == words)) { return; }    // plafond<cartes> : un T
        let file = program.modules[module.imports[k]!];
        for (var i = last; i >= 0 && tokens[i].kind == Kind.Name; i -= 2) {
            put(i, Thing.File(file));
            if (i < 2 || tokens[i - 1].kind != Kind.Dot) { break; }
        }
    }

    // Lequel des imports désignent ces mots, devant un nom qui désigne `next` : deux peuvent finir par le même mot.
    method(int?) importCalled(words: string, next: Thing?) {
        let from = if (next != null) declarationOf(next, module) else null;
        var first: int? = null;
        for (let k, n in module.tree.imports) {
            let rank = if (k < module.imports.length) module.imports[k] else null;
            if (rank == null || !module.tree.isMeant(n, words)) { continue; }
            if (from != null && module.given[k].contains(from.module.rank)) { return k; }
            first ??= k;
        }
        return first;
    }

    private method(Module?) fileCalled(words: string) {
        for (let k, n in module.tree.imports) {
            let rank = if (k < module.imports.length) module.imports[k] else null;
            if (rank != null && (module.tree.isMeant(n, words) || n.text.startsWith(words + "."))) { return program.modules[rank]; }
        }
        return null;
    }

    // --- Déclarations ---

    // Le jeton est ce nom, là où il est déclaré.
    private method declared(name: Name, thing: Thing) { put(rankAt(name.span.start), thing); }

    // Le compilateur ajoute aussi ses propres variables, situées sur un nom qui n'est pas le leur.
    private method declared(variable: Variable) {
        let i = rankAt(variable.span.start);
        if (i != null && !variable.isKnown && tokens[i].text == variable.name) { put(i, Thing.Variable(variable, variable.type)); }
    }

    private method visitDeclarations() {
        for (let s in program.symbols) {
            if (s.module != module || s.template != null) { continue; }
            declared(s.decl.name, Thing.Type(s));
            for (let f in s.ownFields()) { declared(f.decl.name, Thing.Field(f, s)); }
            for (let c in s.statics) { declared(c.decl.name, Thing.Constant(c)); }
            for (let m in s.methods) {
                declared(m.decl.name, Thing.Method(m));
                if (m.decl.body == null) { visitParams(m); }
            }
            for (let c in s.cases) {
                declared(c.name, Thing.Case(c, s));
                for (let f in c.fields) { declared(f.decl.name, Thing.Field(f, s)); }
            }
        }
        let scope = scope();
        for (let c in scope.constants) { if (c.module == module) { declared(c.decl.name, Thing.Constant(c)); } }
        for (let m in scope.methods) {
            if (m.module != module) { continue; }
            declared(m.decl.name, Thing.Method(m));
            if (m.decl.header != null) { visitParams(m); }
        }
        for (let m in scope.added) { if (m.module == module) { declared(m.decl.name, Thing.Method(m)); } }
    }

    // Ceux d'une méthode d'interface ou d'une fonction du C, dont aucun corps ne parle.
    private method visitParams(m: MethodSymbol) {
        for (let i, p in m.decl.params) {
            if (i >= m.params.length) { return; }
            declared(Variable { name: p.name.text, span: p.name.span, type: m.params[i], isParam: true });
        }
    }

    // --- Types écrits ---

    // Ils ne sont pas dans l'arbre typé, qui ne garde que leur sens.
    private method visitTree() {
        let tree = module.tree;
        for (let c in tree.constants) { visit(c); }
        for (let d in tree.types) { visit(d); }
        for (let m in tree.methods) { visit(m); }
        for (let m in tree.added) {
            own = scope().added.find(a => a.decl == m)?.host?.symbol;
            visit(m);
            own = null;
        }
        for (let m in tree.tests) { visit(m); }
    }

    private method visit(d: TypeDecl) {
        let symbol = program.symbols.find(s => s.decl == d && s.template == null) ?? return;
        own = symbol;
        open = d.params.map(p => OpenName { name: p, module: module, owner: typeName(symbol.type) });
        for (let o in open) { declared(o.name, Thing.Open(o)); }
        let parent = d.parent;
        if (parent != null) { visit(parent); }
        for (let name in d.interfaces) { visit(name); }
        for (let c in d.cases) { for (let f in c.fields) { visit(f.type); } }
        for (let c in d.statics) { visit(c); }
        for (let f in d.fields) { visit(f.type); visit(f.value); }
        for (let m in d.constructors) { visit(m); }
        let cleanup = d.cleanup;
        if (cleanup != null) { visit(cleanup); }
        for (let m in d.methods) { visit(m); }
        own = null;
        open = [];
    }

    private method visit(m: Method) {
        let outer = open;
        open = outer.copy();
        for (let p in m.typeParams) {
            let name = OpenName { name: p, module: module, owner: m.name.text };
            open.push(name);
            declared(p, Thing.Open(name));
        }
        visit(m.result);
        visit(m.host);
        for (let p in m.params) { visit(p); }
        let body = m.body;
        if (body != null) { visit(body); }
        open = outer;
    }

    // Aucune variable n'est visible dans la valeur d'une constante : les noms seuls suffisent.
    private method visit(c: Constant) {
        visit(c.type);
        if (c.header != null) { return; }
        let span = c.value.span;
        for (var i = firstFrom(span.start); i < tokens.length && tokens[i].start < span.end(); i++) {
            let thing = if (tokens[i].kind == Kind.Name) byName(i) else null;
            if (thing != null) { put(i, thing); }
        }
    }

    private method visit(p: Param) { visit(p.type); }

    private method visit(t: TypeRef?) {
        if (t == null) { return; }
        match (t.shape) {
            Named(name, args) => { visitNamed(t.span.start, name); visitAll(args); }
            List(element) => visit(element);
            Fixed(element, _) => visit(element);
            Map(value, key) => { visit(value); visit(key); }
            Brackets(element, items) => { visit(element); for (let b in items) { visit(b); } }
            Function(params, result) => { visitAll(params); visit(result); }
        }
    }

    private method visitAll(types: TypeRef[]?) { for (let t in types ?? []) { visit(t); } }

    // Le nom d'un type, et ceux qu'il choisit : Pile<int>.
    private method visit(name: Name) {
        visitNamed(name.span.start, name.text);
        visitAll(name.types);
    }

    private method visitNamed(start: int, name: string) {
        let last = lastOf(start, name) ?? return;
        let chosen = open.find(o => o.name.text == name);
        if (chosen != null) { put(last, Thing.Open(chosen)); return; }
        let type = scope().findType(name);
        if (type != null) { put(last, Thing.Type(type)); }
        nameFile(last - 2);
    }

    // Le jeton du dernier mot de cartes.Point, qui commence là.
    private method(int?) lastOf(start: int, name: string) {
        let first = rankAt(start) ?? return null;
        if (name.endsWith("..")) { return first; }      // int.., le type d'une suite
        let last = first + 2 * (name.split('.').length - 1);
        return if (last < tokens.length && tokens[last].kind == Kind.Name && tokens[last].text == shortName(name)) last else null;
    }

    // int[N], int[Grille.COTE] ou int[Point] : voir Declarations.resolveBrackets.
    private method visit(b: Bracket) {
        let name = b.name ?? return;
        let owner = b.owner;
        let last = lastOf(b.span.start, if (owner != null) "${owner}.${name}" else name) ?? return;
        if (owner != null && !scope().isImport(owner)) {
            let type = scope().findType(owner);
            let member = if (type != null) memberOf(type, name) else null;
            if (member != null) { put(last, member); }
            qualify(last);
            return;
        }
        let words = if (owner != null) "${owner}.${name}" else name;
        let chosen = open.find(o => o.name.text == words);
        let member = if (owner == null) ownStatic(name) else null;
        let type = scope().findType(words);
        let constant = scope().findConstant(words);
        if (chosen != null) { put(last, Thing.Open(chosen)); }
        else if (member != null) { put(last, Thing.Constant(member)); }
        else if (type != null) { put(last, Thing.Type(type)); }
        else if (constant != null) { put(last, Thing.Constant(constant)); }
        nameFile(last - 2);
    }

    private method visit(block: Block) { for (let s in block.statements) { visit(s); } }
    private method visit(s: Stmt?) { if (s != null) { visit(s); } }
    private method visit(e: Expr?) { if (e != null) { visit(e); } }
    private method visitAll(list: Expr[]) { for (let e in list) { visit(e); } }

    private method visit(s: Stmt) {
        match (s.kind) {
            Let(_, _, type, value) => { visit(type); visit(value); }
            Assign(target, _, value) => { visit(target); visit(value); }
            Evaluate(value) => visit(value);
            Nested(block) => visit(block);
            If(condition, body, otherwise) => { visit(condition); visit(body); visit(otherwise); }
            While(condition, body) => { visit(condition); visit(body); }
            For(first, condition, step, body) => { visit(first); visit(condition); visit(step); visit(body); }
            ForEach(_, _, values, body) => { visit(values); visit(body); }
            ForRange(_, range, body) => { visit(range); visit(body); }
            Match(choice) => visit(choice);
            Return(value) => visit(value);
            Give(value) => visit(value);
            Throw(value) => visit(value);
            Try(body, handlers, last) => {
                visit(body);
                for (let h in handlers) { visit(h.type); visit(h.body); }
                if (last != null) { visit(last); }
            }
            Break, Continue => {}
        }
    }

    private method visit(range: Range) { visit(range.first); visit(range.last); visit(range.step); }

    private method visit(choice: Choice) {
        visit(choice.value);
        for (let arm in choice.arms) {
            for (let p in arm.patterns) { visit(p); }
            visit(arm.body);
            visit(arm.value);
        }
    }

    private method visit(p: Pattern) {
        match (p.kind) {
            Case(_, _, _, types) => visitAll(types);
            Value(value) => visit(value);
            Range(range) => { visitNumber(range.first); visitNumber(range.last); }
            OneOf(patterns) => { for (let one in patterns) { visit(one); } }
            Null => {}
        }
    }

    // Le membre « static » que ce nom seul désigne, dans le type où l'on se trouve.
    private method(ConstantSymbol?) ownStatic(name: string) {
        let home = own;
        return if (home != null) program.lineOf(home).find(c => c.findStatic(name) != null)?.findStatic(name) else null;
    }

    // La borne d'un cas : l'arbre typé n'en garde que la valeur.
    private method visitNumber(e: Expr) {
        match (e.kind) {
            Variable(name) => {
                let constant = ownStatic(name) ?? scope().findConstant(name);
                if (constant != null) { put(rankAt(e.span.start), Thing.Constant(constant)); }
            }
            Unary(_, operand) => visitNumber(operand);
            else => {}
        }
    }

    private method visit(e: Expr) {
        match (e.kind) {
            Insert(parts) => visitAll(parts);
            Generic(name) => visit(name);
            Field(base, name) => { visit(base); visitAll(name.types); }
            Access(base, name, args) => { visit(base); visitAll(name.types); visitAll(args ?? []); }
            Call(receiver, name, args) => { visit(receiver); visitAll(name.types); visitAll(args); }
            Apply(callee, args) => { visit(callee); visitAll(args); }
            List(elements) => visitAll(elements);
            Repeat(value, count) => { visit(value); visit(count); }
            Map(keys, values) => { visitAll(keys); visitAll(values); }
            Index(base, index) => { visit(base); visit(index); }
            Object(name, fields) => { visit(name); for (let f in fields) { visit(f.value); } }
            With(base, fields) => { visit(base); for (let f in fields) { visit(f.value); } }
            Let(_, value) => visit(value);
            Is(value, pattern) => { visit(value); visit(pattern); }
            Match(choice) => visit(choice);
            If(condition, first, second) => { visit(condition); visit(first); visit(second); }
            Lambda(params, body) => { for (let p in params) { visit(p); } visit(body); }
            LambdaBlock(params, body) => { for (let p in params) { visit(p); } visit(body); }
            Leave(exit) => visit(exit);
            Unary(_, operand) => visit(operand);
            Binary(_, left, right) => { visit(left); visit(right); }
            Unwrap(operand) => visit(operand);
            Convert(_, value) => visit(value);
            Range(range) => visit(range);
            Integer, Decimal, Boolean, Character, Text, Null, This, Super, Variable => {}
        }
    }

    // --- Arbre typé ---

    private method visitBodies() {
        for (let t in typed.templates) { visit(t); }
        for (let t in typed.types) { if (t.symbol.template == null) { visit(t); } }
        for (let m in typed.openMethods) { if (m.symbol.module == module) { visit(m); } }
        for (let m in typed.methods) { if (m.symbol.module == module && !m.symbol.isVersion) { visit(m); } }
        for (let m in typed.tests) { if (m.symbol.module == module) { visit(m); } }
    }

    private method visit(t: TypedType) {
        if (t.symbol.module != module) { return; }
        for (let v in t.defaults) { visit(v); }
        for (let m in t.constructors) { visit(m); }
        for (let m in t.methods) { visit(m); }
    }

    private method visit(m: TypedMethod) {
        for (let p in m.params) { declared(p); }
        visit(m.body);
    }

    private method visit(block: TypedBlock) { for (let s in block.statements) { visit(s); } }
    private method visit(s: TypedStmt?) { if (s != null) { visit(s); } }
    private method visit(v: Value?) { if (v != null) { visit(v); } }
    private method visitAll(values: Value[]) { for (let v in values) { visit(v); } }

    private method visit(s: TypedStmt) {
        match (s.kind) {
            Let(variable, value) => { declared(variable); visit(value); }
            Assign(target, _, value) => { visit(target); visit(value); }
            Evaluate(value) => visit(value);
            Super(_, args) => visitAll(args);
            Nested(block) => visit(block);
            If(condition, body, otherwise) => { visit(condition); visit(body); visit(otherwise); }
            While(condition, body) => { visit(condition); visit(body); }
            For(first, condition, step, body) => { visit(first); visit(condition); visit(step); visit(body); }
            ForEach(variable, second, values, body) => {
                declared(variable);
                if (second != null) { declared(second); }
                visit(values);
                visit(body);
            }
            ForRange(variable, range, body) => { declared(variable); visit(range); visit(body); }
            Match(choice) => visit(choice);
            Return(value) => visit(value);
            Give(value) => visit(value);
            Throw(value) => visit(value);
            Try(body, handlers, last) => {
                visit(body);
                for (let h in handlers) {
                    declared(h.variable);
                    visit(h.body);
                }
                if (last != null) { visit(last); }
            }
            Invalid, Break, Continue => {}
        }
    }

    private method visit(range: TypedRange) { visit(range.first); visit(range.last); visit(range.step); }

    private method visit(choice: TypedChoice) {
        visit(choice.value);
        for (let arm in choice.arms) {
            for (let p in arm.patterns) { visit(p, choice.value.type); }
            visit(arm.body);
            visit(arm.value);
        }
    }

    private method visit(p: TypedPattern, type: Type) {
        match (p.kind) {
            Case(which, bindings) => {
                let owner = underlying(type).symbol;
                let i = headOf(p.span, which.name.text);
                if (owner != null) { put(i, Thing.Case(which, owner)); }
                qualify(i);
                for (let b in bindings) { visit(b); }
            }
            Type(symbol, bound) => {
                let i = headOf(p.span, symbol.name());
                put(i, Thing.Type(symbol));
                qualify(i);
                if (bound != null) { visit(bound); }
            }
            Value(value) => visit(value);
            OneOf(patterns) => { for (let one in patterns) { visit(one, type); } }
            Invalid, Null, Range => {}
        }
    }

    private method visit(b: BoundName) {
        let variable = b.variable;
        if (variable != null) { declared(variable); }
    }

    private method visit(v: Value) {
        match (v.kind) {
            Local(variable) => {
                if (!variable.isKnown) { put(headOf(v.span, variable.name), Thing.Variable(variable, v.type)); }
            }
            Constant(symbol) => {
                let i = headOf(v.span, symbol.name());
                put(i, Thing.Constant(symbol));
                qualify(i);
            }
            Static(symbol) => {
                let i = headOf(v.span, symbol.name());
                put(i, Thing.Constant(symbol));
                qualify(i);
            }
            Field(base, field) => {
                let owner = field.owner ?? underlying(base.type).symbol;
                if (owner != null) { put(nameAfter(base, v.span, field.decl.name.text), Thing.Field(field, owner)); }
                visit(base);
            }
            Length(base) => { putBuiltin(v, base, "length"); visit(base); }
            Access(_, value, result) => { visit(value); visit(result); }
            Call(receiver, target, args) => {
                visitCall(v, receiver, target, args);
                visit(receiver);
                visitAll(args);
            }
            Builtin(receiver, called, args) => {
                putBuiltin(v, receiver, called);
                visit(receiver);
                visitAll(args);
            }
            Random(range) => { putBuiltin(v, null, "random"); if (range != null) { visit(range); } }
            Apply(callee, args) => { visit(callee); visitAll(args); }
            Insert(parts) => visitAll(parts);
            List(elements) => visitAll(elements);
            Repeat(value, count) => { visit(value); visit(count); }
            Map(keys, values) => { visitAll(keys); visitAll(values); }
            Index(base, index) => { visit(base); visit(index); }
            Object(symbol, fields) => {
                let i = headOf(v.span, symbol.name());
                put(i, Thing.Type(symbol));
                qualify(i);
                visit(fields, symbol);
            }
            With(base, fields, _) => { visit(base); visit(fields, base.type.symbol!); }
            Let(variable, value) => { declared(variable); visit(value); }
            Is(value, pattern) => { visit(value); visit(pattern, value.type); }
            Case(which, args) => {
                let owner = underlying(v.type).symbol;
                let i = headOf(v.span, which.name.text);
                if (owner != null) { put(i, Thing.Case(which, owner)); }
                qualify(i);
                visitAll(args);
            }
            Match(choice) => visit(choice);
            If(condition, values) => { visit(condition); visitAll(values); }
            Otherwise(_, value, values) => { visit(value); visitAll(values); }
            OrLeave(_, value, _, exit) => { visit(value); visit(exit); }
            Lambda(l) => {
                visit(l.boundValue);    // avant la suite, qui en parle au même endroit
                if (l.target != null || l.boundValue != null) { visitTarget(l); return; }
                for (let x in l.variables) { declared(x); }
                visit(l.value);
                let block = l.statements;
                if (block != null) { visit(block); }
            }
            Unary(_, operand) => visit(operand);
            Binary(_, left, right) => { visit(left); visit(right); }
            Unwrap(operand) => visit(operand);
            Convert(value) => visit(value);
            Adapt(value) => visit(value);
            Invalid, Integer, Decimal, Boolean, Character, Text, Null, This, Super => {}
        }
    }

    private method visit(fields: GivenField[], symbol: TypeSymbol) {
        for (let f in fields) {
            let field = f.field;
            if (field != null) { declared(f.name, Thing.Field(field, field.owner ?? symbol)); }
            visit(f.value);
        }
    }

    private method visitCall(v: Value, receiver: Value?, target: MethodSymbol, args: Value[]) {
        if (target.isOrder()) { return; }   // ajoutée par le compilateur
        let constant = if (target.decl.isValue) program.constants.find(c => c.reader == target) else null;
        let name = target.name();
        let i = if (receiver != null) nameAfter(receiver, v.span, name) else headOf(v.span, name);
        let isInside = target.module.isLibrary && !module.isLibrary && (i == null || target.decl.isPrivate);
        if (!isInside || !putInside(v, args)) {
            put(i, if (constant != null) Thing.Constant(constant) else Thing.Method(target));
            if (receiver == null) { qualify(i); }
        }
    }

    // Une méthode intégrée qui est elle-même écrite en Gallop, parfois sous un autre nom : sleep, ou t.parallelMap.
    private method(bool) putInside(v: Value, args: Value[]) {
        let at = firstFrom(if (args.length > 0) args[0].span.end() else v.span.start);
        let isAfter = args.length > 0 && tokens[at].kind == Kind.Dot;
        let word = if (isAfter) at + 1 else firstFrom(v.span.start);
        let type = if (isAfter) args[0].type else null;
        let known = builtinNamed(type, tokens[word].text);
        if (known != null) { put(word, Thing.Builtin(known, type)); }
        return known != null;
    }

    // Une méthode désignée par son nom : la valeur de la fonction est l'appel qu'en fait le compilateur.
    private method visitTarget(l: Lambda) {
        let value = l.value ?? return;
        if (bareOf(value).kind is Call(_, target, _)) {
            var i = firstFrom(l.span.end()) - 1;    // c'est la fin de l'expression
            while (i > 0 && tokens[i].start > l.span.start && tokens[i].text != target.name()) { i--; }
            put(i, Thing.Method(target));
            if (l.boundValue == null) { qualify(i); }
        }
    }

    private method putBuiltin(v: Value, receiver: Value?, name: string) {
        let known = builtinNamed(receiver?.type, name) ?? return;
        put(if (receiver != null) nameAfter(receiver, v.span, name) else headOf(v.span, name), Thing.Builtin(known, receiver?.type));
    }

    // --- D'après le nom seul ---

    // Là où l'arbre du programme ne dit rien, comme à côté d'une erreur.
    private method(Thing?) byName(i: int) {
        if (tokens[i].kind != Kind.Name) { return null; }
        let scope = scope();
        let words = wordsAt(tokens, i);
        let chosen = if (words.contains(".")) null else openNames(i).find(o => o.name.text == words);
        if (chosen != null) { return Thing.Open(chosen); }      // il passe devant un import du même nom
        let imported = module.tree.imports.any(n => n.text.startsWith(words + ".")) || scope.isImport(words);
        if (imported && tokens[i + 1].kind == Kind.Dot) { // cartes, dans cartes.Point
            let file = fileCalled(words);
            if (file != null) { return Thing.File(file); }
        }
        let isFar = words.contains(".") && scope.isImport(words.substring(0, words.length - tokens[i].text.length - 1));
        let name = if (isFar) words else tokens[i].text;
        if (!isFar && i > 1 && tokens[i - 1].kind is Dot or QuestionDot) {
            let isThis = tokens[i - 2].kind == Kind.This;
            let owner = if (isThis) ownerAt(i, false) ?? addedAt(i)?.host?.symbol else scope.findType(wordsAt(tokens, i - 2));
            let field = if (isThis) owner?.findField(name) else null;
            if (field != null) { return Thing.Field(field, field.owner ?? owner!); }
            let member = if (owner != null) memberOf(owner, name) else null;
            if (member != null) { return member; }
            let known = builtins().find(b => b.home != Home.Global && b.name == name);
            let extra = scope.added.find(m => m.decl.name.text == name);
            return if (known != null) Thing.Builtin(known, null) else if (extra != null) Thing.Method(extra) else null;
        }
        let owner = ownerAt(i, false) ?? addedAt(i)?.host?.symbol;
        let member = if (owner != null) shortMember(owner, name) else null;
        let isBase = tokens[i + 1].kind == Kind.Dot;        // une méthode n'a pas de membres : dans verse.CENT, c'est un type
        let isMethod = member is Method;
        if (member != null && !(isBase && isMethod)) { return member; }
        let type = scope.findType(name);
        if (type != null) { return Thing.Type(type); }
        let constant = scope.findConstant(name);
        if (constant != null) { return Thing.Constant(constant); }
        let targets = scope.methodsCalled(name);
        if (targets.length > 0) { return Thing.Method(targets[0]); }
        let known = builtins().find(b => b.home == Home.Global && b.name == name);
        return if (known != null) Thing.Builtin(known, null) else null;
    }

    // Les types à choisir que l'on peut écrire à la place de ce jeton : ceux de la déclaration qui le contient, puis ceux
    // de la méthode.
    method(OpenName[]) openNames(i: int) {
        let names: OpenName[] = [];
        let owner = ownerAt(i, true);
        if (owner != null) {
            for (let p in owner.decl.params) { names.push(OpenName { name: p, module: module, owner: typeName(owner.type) }); }
        }
        let at = tokens[i].start;
        let add = (methods: Method[]) => {
            for (let m in methods) {
                let body = m.body;
                if (m.typeParams.length == 0 || body == null || at > body.close.start || at < startOf(m)) { continue; }
                for (let p in m.typeParams) { names.push(OpenName { name: p, module: module, owner: m.name.text }); }
            }
        };
        if (owner != null) { add(owner.decl.methods); } else { add(module.tree.methods); add(module.tree.added); }
        return names;
    }

    // La méthode ajoutée à un type dont le corps contient ce jeton : on y écrit les membres de ce type sans leur objet.
    method(MethodSymbol?) addedAt(i: int) {
        let at = tokens[i].start;
        return scope().added.find(m => m.module == module && m.decl.body != null && at > m.decl.name.span.start && at <= m.decl.body!.close.start);
    }

    // Là où est écrit « method » : le type que renvoie une méthode est avant son nom.
    private method(int) startOf(m: Method) {
        for (let i in firstFrom(m.name.span.start) - 1..0 by -1) {
            if (tokens[i].kind == Kind.Method) { return tokens[i].start; }
        }
        return m.name.span.start;
    }

    // Le type dont la déclaration contient ce jeton ; null s'il est en dehors. `inHeader` : aussi avant son accolade, comme
    // dans « class Fixe<T> implements Boite<T> ».
    method(TypeSymbol?) ownerAt(i: int, inHeader: bool) {
        for (let e in extents ?? listExtents()) {
            if (e.name < i && i <= e.close) { return if (inHeader || i > e.open) e.symbol else null; }
        }
        return null;
    }

    private method(Extent[]) listExtents() {
        let list: Extent[] = [];
        for (let s in program.symbols) {
            let name = if (s.template == null && s.module == module) rankAt(s.decl.name.span.start) else null;
            if (name == null) { continue; }
            var start = tokens.length;
            var depth = 0;
            var i = name + 1;
            while (i < tokens.length) {
                match (tokens[i].kind) {
                    LeftBrace => { if (depth == 0) { start = i; } depth++; }
                    RightBrace => depth--;
                    else => {}
                }
                if (depth == 0 && start < tokens.length || depth < 0) { break; }
                i++;
            }
            list.push(Extent { symbol: s, name: name, open: start, close: i });
        }
        list.sortDownBy(e => e.name);      // dans un programme mal fermé, le dernier commencé l'emporte
        extents = list;
        return list;
    }
}

// Les noms reliés par des points qui finissent à ce jeton : cartes.Point.
method(string) wordsAt(tokens: Token[], i: int) {
    if (i < 0) { return ""; }
    var words = tokens[i].text;
    for (var at = i; at > 1 && tokens[at - 1].kind == Kind.Dot && tokens[at - 2].kind == Kind.Name; at -= 2) {
        words = "${tokens[at - 2].text}.${words}";
    }
    return words;
}

// Le début du type qui finit à ce jeton : celui de Pile dans Pile<int>.
method(int) typeStart(tokens: Token[], last: int) {
    if (last < 1 || tokens[last].kind != Kind.Greater) { return last; }
    var depth = 0;
    for (let i in last..1 by -1) {
        if (tokens[i].kind == Kind.Greater) { depth++; }
        if (tokens[i].kind == Kind.Less) { depth--; }
        if (depth == 0) { return i - 1; }
    }
    return last;
}

// Dans le type `home`, ou en dehors de tout type, voit-on ce membre de `owner` ?
method(bool) isSeen(program: Declarations, home: TypeSymbol?, owner: TypeSymbol, isPrivate: bool, isProtected: bool) {
    if (!isPrivate && !isProtected) { return true; }
    return home != null && (home == owner || isProtected && program.lineOf(home).any(c => c.decl == owner.decl));
}

// Le rang du signe qui ferme celui-ci ; null s'il manque.
method(int?) closingOf(tokens: Token[], open: int) {
    var depth = 0;
    for (let i in open..<tokens.length) {
        match (tokens[i].kind) {
            LeftParen, LeftBrace, LeftBracket, StringStart, InsertStart => depth++;
            RightParen, RightBrace, RightBracket, StringEnd, InsertEnd => depth--;
            else => {}
        }
        if (depth == 0) { return i; }
    }
    return null;
}

// Dans un type, `nom` seul : l'un de ses membres, ou de ceux que lui montrent les classes dont il hérite.
private method(Thing?) shortMember(owner: TypeSymbol, name: string) {
    for (let c in owner.line()) {
        let member = memberOf(c, name);
        let isHidden = match (member) {
            Constant(symbol) => symbol.decl.isPrivate;
            Method(target) => target.decl.isPrivate;
            else => false;
        };
        if (member != null && (c == owner || !isHidden)) { return member; }
    }
    return null;
}

// Type.nom
private method(Thing?) memberOf(owner: TypeSymbol, name: string) {
    let which = owner.findCase(name);
    if (which != null) { return Thing.Case(which, owner); }
    let constant = owner.findStatic(name);
    if (constant != null) { return Thing.Constant(constant); }
    let target = owner.methods.find(m => m.decl.name.text == name);
    return if (target != null) Thing.Method(target) else null;
}

private method(Builtin?) builtinNamed(receiver: Type?, name: string) {
    let home = if (receiver != null) homeOf(receiver) else Home.Global;
    return if (home != null) builtins().find(b => b.home == home && b.name == name) else null;
}

// Les méthodes intégrées de ce type ; null s'il n'en a pas.
method(Home?) homeOf(type: Type) {
    return match (underlying(type).shape) {
        String => Home.Text;
        Char => Home.Letter;
        List, Fixed => Home.List;
        Map => Home.Map;
        else => if (isPlain(underlying(type))) Home.Number else null;
    };
}

// --- Reconnaître --------------------------------------------------------------------

// Là où cette chose est déclarée. `module` : le fichier où on l'a trouvée, qui est celui d'une variable.
method(Place?) declarationOf(thing: Thing, module: Module) {
    return match (thing) {
        Variable(variable, _) => Place { module: module, span: variable.span };
        Field(field, owner) => Place { module: owner.module, span: field.decl.name.span };
        Method(target) => Place { module: target.module, span: target.decl.name.span };
        Type(symbol) => Place { module: symbol.module, span: symbol.decl.name.span };
        Case(which, owner) => Place { module: owner.module, span: which.name.span };
        Constant(symbol) => Place { module: symbol.module, span: symbol.decl.name.span };
        Open(open) => Place { module: open.module, span: open.name.span };
        File(file) => Place { module: file, span: Span { start: 0, length: 0 } };
        Builtin => null;
    };
}

// Ce qui la distingue de toutes les autres, même dans une autre analyse des mêmes fichiers. Les versions d'un type générique
// ont la même que lui, et un constructeur celle de sa classe : c'est son nom que l'on écrit pour l'appeler.
method(string) keyOf(thing: Thing, module: Module) {
    match (thing) {
        Builtin(builtin, _) => return "${builtin.home}.${builtin.name}";
        File(file) => return file.source.path;
        Method(target) => {
            if (target.decl.isConstructor && target.owner != null) { return keyOf(Thing.Type(target.owner!), module); }
        }
        else => {}
    }
    let place = declarationOf(thing, module)!;
    return "${place.module.source.path}:${place.span.start}";
}

test "dit ce que désigne chaque nom, même s'il en cache un autre" {
    let text = """
        class Pile<T> { let t: T[] = []; method(T) haut() { return t[0]; } }
        enum Sens { Haut, Tour(angle: int) }
        let MAX = 3;
        method(int) f(MAX: int) { return MAX; }
        method main() {
            let s = Sens.Tour(MAX);
            match (s) { Tour(a) => println(a); Haut => { } }
            println(Pile<int> { }.haut());
        }
        method compte(t: int[MAX], n: int) {
            if (!(n is 1..MAX)) { }
        }
        method(int) choisit(n: int?, autre: int) { return n ?? return autre + MAX; }
        let ZEROS = [0; MAX];
        """;
    let files: string[string] = [];
    let a = analyseFile("jeu.gp", text, files, null);
    let known = (mark: string) => {
        let thing = a.names().thingAt(a.nameAt(text.indexOf(mark)! + mark.length)!);
        return match (thing) {
            null => "rien"; Variable => "variable"; Field => "champ"; Method => "méthode"; Type => "type"; Case => "cas"; Constant => "constante";
            Open => "type à choisir"; Builtin => "langage"; File => "fichier";
        };
    };
    check(known("return MA") == "variable");
    check(known("?? return autr") == "variable");
    check(known("autre + MA") == "constante");
    check(known("Tour(MA") == "constante");
    check(known("int[MA") == "constante");
    check(known("1..MA") == "constante");
    // Celui-ci n'est pas deviné d'après son seul nom, que pourrait aussi porter une méthode.
    for (let mark in ["int[MA", "1..MA", "[0; MA"]) { check(a.names().isSure(a.nameAt(text.indexOf(mark)! + mark.length)!)); }
    check(known("{ Tou") == "cas");
    check(known("let t: ") == "type à choisir");
    check(known("return ") == "champ");
    check(known("}.ha") == "méthode");
    check(known("println(Pil") == "type");
    check(known("printl") == "langage");
}

test "connaît les noms d'une suite de « ?. »" {
    let text = """
        class Noeud { var nom: string = ""; var suivant: Noeud? = null; let enfants: Noeud[] = []; }
        method f(objet: Noeud?) {
            objet?.nom = "a";
            objet?.suivant?.nom += "b";
            println(objet?.enfants[0].nom.length ?? 0);
            if (objet?.nom == "a") { println(objet.nom); }
        }
        method main() { }
        """;
    let files: string[string] = [];
    let a = analyseFile("a.gp", text, files, null);
    check(a.messages.length == 0);
    var objects = 0;
    var names = 0;
    for (let i, token in a.tokens) {
        match (a.names().thingAt(i)) {
            Variable(variable, _) => { if (variable.isParam && token.text == "objet") { objects++; } }
            Field(field, _) => { if (field.decl.name.text == token.text) { names++; } }
            else => { }
        }
    }
    check(objects == 6);
    check(names == 10);
}

test "distingue deux fichiers du même nom" {
    let files: string[string] = [];
    files["/p/cartes.gp"] = "let CENT = 100;\nlet SEUL = 1;\n";
    files["/p/a/cartes.gp"] = "let CENT = 200;\n";
    files["/p/b/cartes.gp"] = "let CENT = 300;\nlet DEUX = 2;\n";
    // Où est déclaré ce nom, et que désigne « cartes » juste avant ?
    let from = (imports: string, name: string) => {
        let text = "${imports}\nmethod main() { println(${name}); }\n";
        let a = analyseFile("/p/jeu.gp", text, files, null);
        if (a.report.errors > 0) { return a.report.messages[0].text; }
        let i = a.nameAt(text.indexOf(");")!)!;
        let file = if (a.names().thingAt(i - 2) is File(module)) module.name else "rien";
        return "${declarationOf(a.names().thingAt(i)!, a.module())!.module.name} ${file}";
    };
    let both = "import a.cartes;\nimport cartes;";
    check(from(both, "cartes.CENT") == "cartes cartes");        // le chemin entier passe devant
    check(from(both, "a.cartes.CENT") == "a.cartes a.cartes");
    check(from(both, "cartes.SEUL") == "cartes cartes");
    let deep = "import a.cartes;\nimport b.cartes;";
    check(from(deep, "cartes.DEUX") == "b.cartes b.cartes");
    check(from(deep, "cartes.CENT").contains("écris « a.cartes.CENT » ou « b.cartes.CENT »"));
}
