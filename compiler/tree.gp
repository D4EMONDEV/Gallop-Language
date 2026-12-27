// Affiche l'arbre syntaxique d'un fichier, pour « gallop tree ».
import ast;
import display;
import source;

// Le fichier C d'où vient ce qui est annoncé dans un bloc « extern ».
private method(string) originText(header: Extern?) { return if (header != null) " du C (${header.file.text})" else ""; }

// Un nœud par ligne, sous celui qui le contient : description ligne:colonne+longueur
class TreePrinter {
    let places: Places;
    var margin: string = "";

    method node(text: string, span: Span) { println("${margin}${text} ${places.of(span)}"); }

    // Un nœud qui porte un nom a deux positions : la sienne, puis celle du nom.
    method node(text: string, span: Span, name: Name) {
        println("${margin}${text} ${places.of(span)} ${places.of(name.span)}");
    }

    method inside(action: () => void) {
        let before = margin;
        margin = before + "  ";
        action();
        margin = before;
    }

    // --- Déclarations ---

    method show(program: Program) {
        for (let name in program.imports) { node("import ${name.text}", name.span); }
        for (let e in program.externs) {
            node("extern ${e.file.text}", e.file.span);
            inside(() => { for (let l in e.libraries) { node("bibliothèque ${l.text}", l.span); } });
        }
        for (let c in program.constants) { show("constante", c); }
        for (let type in program.types) { show(type); }
        for (let m in program.methods) { show(m); }
        for (let m in program.added) { show(m); }
        for (let t in program.tests) {
            node("test ${quoted(t.name.text)}", t.name.span);
            inside(() => show(t.body!));
        }
    }

    method show(what: string, c: Constant) {
        node("${what} ${c.name.text}${visibilityText(c.isPrivate, c.isProtected)}${originText(c.header)}", c.name.span);
        inside(() => {
            if (c.type != null) { show(c.type!); }
            if (c.header == null) { show(c.value); }
        });
    }

    method show(type: TypeDecl) {
        let word = kindText(type.kind);
        node("${word} ${type.name.text}${if (type.isPrivate) " private" else ""}${if (type.isAbstract) " abstract" else ""}"
            + originText(type.header), type.name.span);
        inside(() => {
            for (let p in type.params) { node("type à choisir ${p.text}", p.span); }
            let parent = type.parent;
            if (parent != null) {
                node("hérite de ${parent.text}", parent.span);
                showTypes(parent.types);
            }
            for (let i in type.interfaces) {
                node("implémente ${i.text}", i.span);
                showTypes(i.types);
            }
            for (let c in type.cases) {
                node("cas ${c.name.text}", c.name.span);
                inside(() => { for (let f in c.fields) { show("donnée", f); } });
            }
            for (let c in type.statics) { show("champ static ${bindingText(c.binding)}", c); }
            for (let f in type.fields) { show("champ ${bindingText(f.binding)}", f); }
            for (let m in type.constructors) { show(m); }
            if (type.cleanup != null) { show(type.cleanup!); }
            for (let m in type.methods) { show(m); }
        });
    }

    method show(what: string, field: Field) {
        node("${what} ${field.name.text}${visibilityText(field.isPrivate, field.isProtected)}", field.name.span);
        inside(() => {
            show(field.type);
            let json = field.json;
            if (json != null) { node("nom en JSON ${json.text}", json.span); }
            if (field.value != null) { show(field.value!); }
        });
    }

    method show(m: Method) {
        let word = if (m.isConstructor) "constructeur ${m.name.text}" else if (m.isDestructor()) "destructeur"
            else "méthode ${m.name.text}";
        node("${word}${visibilityText(m.isPrivate, m.isProtected)}${if (m.isStatic) " static" else ""}"
            + "${if (m.isAbstract) " abstract" else ""}${if (m.isOverride) " override" else ""}${originText(m.header)}", m.name.span);
        inside(() => {
            for (let p in m.typeParams) { node("type à choisir ${p.text}", p.span); }
            let host = m.host;
            if (host != null) {
                node("ajoutée à", host.span);
                inside(() => show(host));
            }
            show(m.result);
            for (let p in m.params) { show(p); }
            if (m.body != null) { show(m.body!); }
        });
    }

    method show(param: Param) {
        node("paramètre ${param.name.text}", param.name.span);
        let type = param.type;
        if (type != null) { inside(() => show(type)); }
    }

    // Les types écrits entre < et >, après un nom.
    method showTypes(types: TypeRef[]?) {
        if (types != null) { inside(() => { for (let t in types) { show(t); } }); }
    }

    method show(type: TypeRef) {
        let mark = if (type.isNullable) "?" else "";
        match (type.shape) {
            Named(name, args) => {
                node("type ${name}${mark}", type.span);
                showTypes(args);
            }
            List(element) => {
                node("type tableau${mark}", type.span);
                inside(() => show(element));
            }
            Fixed(element, size) => {
                node("type tableau de ${size}${mark}", type.span);
                inside(() => show(element));
            }
            Map(value, key) => {
                node("type dictionnaire${mark}", type.span);
                inside(() => { show(value); show(key); });
            }
            Brackets(element, items) => {
                node("type à crochets${mark}", type.span);
                inside(() => {
                    show(element);
                    for (let b in items) {
                        let size = b.size;
                        let owner = b.owner;
                        node(if (size != null) "taille ${size}"
                            else "nom ${if (owner != null) "${owner}." else ""}${b.name!}", b.span);
                    }
                });
            }
            Function(params, result) => {
                node("type fonction${mark}", type.span);
                inside(() => {
                    for (let p in params) { show(p); }
                    show(result);
                });
            }
        }
    }

    // --- Instructions ---

    method show(block: Block) {
        node("bloc", block.close);
        inside(() => { for (let s in block.statements) { show(s); } });
    }

    method show(statement: Stmt?) {
        if (statement == null) { println("${margin}rien"); } else { show(statement); }
    }

    method show(value: Expr?) {
        if (value == null) { println("${margin}rien"); } else { show(value); }
    }

    method show(statement: Stmt) {
        let span = statement.span;
        match (statement.kind) {
            Let(name, binding, type, value) => {
                node("${bindingText(binding)} ${name.text}", span, name);
                inside(() => {
                    if (type != null) { show(type); }
                    show(value);
                });
            }
            Assign(target, op, value) => {
                node("affectation ${if (op != null) opText(op) else "="}", span);
                inside(() => { show(target); show(value); });
            }
            Evaluate(value) => {
                node("expression", span);
                inside(() => show(value));
            }
            Nested(block) => {
                node("instructions", span);
                inside(() => show(block));
            }
            If(condition, body, otherwise) => {
                node("if", span);
                inside(() => {
                    show(condition);
                    show(body);
                    if (otherwise != null) { show(otherwise); }
                });
            }
            While(condition, body) => {
                node("while", span);
                inside(() => { show(condition); show(body); });
            }
            For(first, condition, step, body) => {
                node("for", span);
                inside(() => { show(first); show(condition); show(step); show(body); });
            }
            ForEach(name, second, values, body) => {
                node("parcours ${name.text}", span, name);
                inside(() => {
                    if (second != null) { node("valeur ${second.text}", second.span); }
                    show(values);
                    show(body);
                });
            }
            ForRange(name, range, body) => {
                node("parcours ${name.text}", span, name);
                inside(() => { show(range); show(body); });
            }
            Match(choice) => {
                node("choix", span);
                inside(() => show(choice));
            }
            Return(value) => {
                node("return", span);
                if (value != null) { inside(() => show(value)); }
            }
            Give(value) => {
                node("give", span);
                inside(() => show(value));
            }
            Throw(value) => {
                node("throw", span);
                inside(() => show(value));
            }
            Try(body, handlers, last) => {
                node("try", span);
                inside(() => {
                    show(body);
                    for (let h in handlers) {
                        node("catch ${h.name.text}", h.span, h.name);
                        inside(() => {
                            if (h.type != null) { show(h.type!); }
                            show(h.body);
                        });
                    }
                    if (last != null) { node("finally", last.close); inside(() => show(last)); }
                });
            }
            Break => node("break", span);
            Continue => node("continue", span);
        }
    }

    method show(range: Range) {
        node("suite ${if (range.isExclusive) "..<" else ".."}", range.span);
        inside(() => { show(range.first); show(range.last); if (range.step != null) { show(range.step); } });
    }

    method show(choice: Choice) {
        node("match", choice.span);
        inside(() => {
            show(choice.value);
            for (let arm in choice.arms) {
                if (arm.isElse) { node("else", arm.span); } else { node("cas", arm.span); }
                inside(() => {
                    for (let p in arm.patterns) { show(p); }
                    if (arm.value != null) { show(arm.value); } else { show(arm.body); }
                });
            }
        });
    }

    method show(pattern: Pattern) {
        match (pattern.kind) {
            Null => node("motif null", pattern.span);
            Value(value) => {
                node("motif valeur", pattern.span);
                inside(() => show(value));
            }
            Range(range) => {
                node("motif suite", pattern.span);
                inside(() => show(range));
            }
            OneOf(patterns) => {
                node("motifs", pattern.span);
                inside(() => { for (let p in patterns) { show(p); } });
            }
            Case(owner, name, bindings, types) => {
                let text = if (owner != null) "${owner}.${name}" else name;
                node("motif ${text}${if (bindings != null) "()" else ""}", pattern.span);
                showTypes(types);
                if (bindings != null) {
                    inside(() => { for (let b in bindings) { node("donnée ${b.text}", b.span); } });
                }
            }
        }
    }

    // --- Expressions ---

    method showAll(list: Expr[]) { for (let e in list) { show(e); } }

    method show(e: Expr) {
        let span = e.span;
        match (e.kind) {
            Integer(value) => node("entier ${value}", span);
            Decimal(value) => node("décimal ${value}", span);
            Boolean(value) => node("${value}", span);
            Character(code) => node("caractère ${code}", span);
            Text(value) => node("texte ${quoted(value)}", span);
            Null => node("null", span);
            This => node("this", span);
            Super => node("super", span);
            Variable(name) => node("nom ${name}", span);
            Generic(name) => {
                node("type ${name.text}", span);
                showTypes(name.types);
            }
            Insert(parts) => {
                node("interpolation", span);
                inside(() => showAll(parts));
            }
            Field(base, name) => {
                node("champ ${name.text}", span, name);
                inside(() => show(base));
            }
            Access(base, name, args) => {
                node("${if (args != null) "appel" else "champ"} ?.${name.text}", span, name);
                showTypes(name.types);
                inside(() => {
                    show(base);
                    if (args != null) { showAll(args); }
                });
            }
            Range(range) => show(range);
            Call(receiver, name, args) => {
                node("appel ${if (receiver != null) "." else ""}${name.text}", span, name);
                showTypes(name.types);
                inside(() => {
                    if (receiver != null) { show(receiver); }
                    showAll(args);
                });
            }
            Apply(callee, args) => {
                node("appel d'une valeur", span);
                inside(() => { show(callee); showAll(args); });
            }
            List(elements) => {
                node("tableau", span);
                inside(() => showAll(elements));
            }
            Repeat(value, count) => {
                node("tableau rempli", span);
                inside(() => { show(value); show(count); });
            }
            Map(keys, values) => {
                node("dictionnaire", span);
                inside(() => {
                    for (let i, key in keys) { show(key); show(values[i]); }
                });
            }
            Index(base, index) => {
                node("indice", span);
                inside(() => { show(base); show(index); });
            }
            Object(name, fields) => {
                node("objet ${name.text}", span, name);
                showTypes(name.types);
                inside(() => {
                    for (let f in fields) {
                        node("champ ${f.name.text}", f.name.span);
                        inside(() => show(f.value));
                    }
                });
            }
            With(base, fields) => {
                node("copie", span);
                inside(() => {
                    show(base);
                    for (let f in fields) {
                        node("champ ${f.name.text}", f.name.span);
                        inside(() => show(f.value));
                    }
                });
            }
            Let(name, value) => {
                node("nom ${name.text}", span, name);
                inside(() => show(value));
            }
            Is(value, pattern) => {
                node("is", span);
                inside(() => { show(value); show(pattern); });
            }
            Match(choice) => show(choice);
            If(condition, first, second) => {
                node("if en valeur", span);
                inside(() => { show(condition); show(first); show(second); });
            }
            Lambda(params, body) => {
                node("fonction", span);
                inside(() => {
                    for (let p in params) { show(p); }
                    show(body);
                });
            }
            LambdaBlock(params, body) => {
                node("fonction", span);
                inside(() => {
                    for (let p in params) { show(p); }
                    show(body);
                });
            }
            Leave(exit) => show(exit);
            Unary(op, operand) => {
                node("unaire ${opText(op)}", span);
                inside(() => show(operand));
            }
            Binary(op, left, right) => {
                node("binaire ${opText(op)}", span);
                inside(() => { show(left); show(right); });
            }
            Unwrap(operand) => {
                node("non null", span);
                inside(() => show(operand));
            }
            Convert(target, value) => {
                node("conversion ${target.text}", span);
                inside(() => show(value));
            }
        }
    }
}

method showTree(source: Source, program: Program) { TreePrinter { places: Places(source.text) }.show(program); }
