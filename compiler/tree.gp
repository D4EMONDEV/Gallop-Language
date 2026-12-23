// Affiche l'arbre syntaxique d'un fichier, pour « gallop tree ».
import ast;
import display;
import source;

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
        for (let type in program.types) { show(type); }
        for (let m in program.methods) { show(m); }
    }

    method show(type: TypeDecl) {
        let word = match (type.kind) { Class => "class"; Struct => "struct"; Enum => "enum"; };
        node("${word} ${type.name.text}${if (type.isPrivate) " private" else ""}", type.name.span);
        inside(() => {
            for (let c in type.cases) {
                node("cas ${c.name.text}", c.name.span);
                inside(() => { for (let f in c.fields) { show("donnée", f); } });
            }
            for (let f in type.fields) { show("champ ${bindingText(f.binding)}", f); }
            for (let m in type.constructors) { show(m); }
            for (let m in type.methods) { show(m); }
        });
    }

    method show(what: string, field: Field) {
        node("${what} ${field.name.text}", field.name.span);
        inside(() => {
            show(field.type);
            if (field.value != null) { show(field.value!); }
        });
    }

    method show(m: Method) {
        let word = if (m.isConstructor) "constructeur" else "méthode";
        node("${word} ${m.name.text}${if (m.isPrivate) " private" else ""}", m.name.span);
        inside(() => {
            show(m.result);
            for (let p in m.params) { show(p); }
            show(m.body);
        });
    }

    method show(param: Param) {
        node("paramètre ${param.name.text}", param.name.span);
        let type = param.type;
        if (type != null) { inside(() => show(type)); }
    }

    method show(type: TypeRef) {
        let mark = if (type.isNullable) "?" else "";
        match (type.shape) {
            Named(name) => node("type ${name}${mark}", type.span);
            List(element) => {
                node("type tableau${mark}", type.span);
                inside(() => show(element));
            }
            Map(value, key) => {
                node("type dictionnaire${mark}", type.span);
                inside(() => { show(value); show(key); });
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
            Match(choice) => {
                node("choix", span);
                inside(() => show(choice));
            }
            Return(value) => {
                node("return", span);
                if (value != null) { inside(() => show(value)); }
            }
            Break => node("break", span);
            Continue => node("continue", span);
        }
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
            Case(owner, name, bindings) => {
                let text = if (owner != null) "${owner}.${name}" else name;
                node("motif ${text}${if (bindings != null) "()" else ""}", pattern.span);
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
            Variable(name) => node("nom ${name}", span);
            Insert(parts) => {
                node("interpolation", span);
                inside(() => showAll(parts));
            }
            Field(base, name) => {
                node("champ ${name.text}", span, name);
                inside(() => show(base));
            }
            Call(receiver, name, args) => {
                node("appel ${if (receiver != null) "." else ""}${name.text}", span, name);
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
            Map(keys, values) => {
                node("dictionnaire", span);
                inside(() => {
                    for (var i = 0; i < keys.length; i++) { show(keys[i]); show(values[i]); }
                });
            }
            Index(base, index) => {
                node("indice", span);
                inside(() => { show(base); show(index); });
            }
            Object(name, fields) => {
                node("objet ${name.text}", span, name);
                inside(() => {
                    for (let f in fields) {
                        node("champ ${f.name.text}", f.name.span);
                        inside(() => show(f.value));
                    }
                });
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
