// Affiche un programme avec tous ses types, pour « gallop types ».
import ast;
import declarations;
import display;
import modules;
import source;
import type;
import typed;

// Un nœud par ligne, sous celui qui le contient. Chaque valeur est suivie de son type, chaque variable de l'endroit
// où elle est déclarée.
class TypePrinter {
    let program: Declarations;
    let places: Places[];       // un par fichier
    var here: Places;           // celui du fichier affiché
    var margin: string = "";

    method node(text: string, span: Span) { println("${margin}${text} ${here.of(span)}"); }
    method node(text: string, v: Value) { node("${text} : ${typeName(v.type)}", v.span); }

    method inside(action: () => void) {
        let before = margin;
        margin = before + "  ";
        action();
        margin = before;
    }

    // --- Déclarations ---

    method show(typed: TypedProgram) {
        for (let scope in program.scopes) {
            let m = scope.module;
            println("fichier ${m.file}, module ${m.name}");
            for (let i in m.imports) {
                if (i != null) { println("  importe ${program.modules[i].file}"); }
            }
            for (let t in scope.types) { println("  voit ${t.label} de ${t.module.file}"); }
            for (let f in scope.methods) { println("  voit ${describe(f)} de ${f.module.file}"); }
        }
        for (let t in typed.types) { show(t); }
        for (let m in typed.methods) { show(m, if (m.symbol == program.main) ", point d'entrée" else ""); }
    }

    method show(t: TypedType) {
        let s = t.symbol;
        here = places[s.module.rank];
        let word = match (s.decl.kind) { Class => "class"; Struct => "struct"; Enum => "enum"; };
        node("${word} ${s.label}${if (s.hasRefs) " avec références" else ""}", s.decl.name.span);
        inside(() => {
            for (let c in s.cases) {
                node("cas ${c.name.text}", c.name.span);
                inside(() => { for (let f in c.fields) { show("donnée", f, null); } });
            }
            for (let f in s.fields) { show("champ", f, t.defaults[f.index]); }
            for (let m in t.constructors) { show(m, ""); }
            for (let m in t.methods) { show(m, ""); }
        });
    }

    method show(what: string, f: FieldSymbol, value: Value?) {
        node("${what} ${f.decl.name.text}: ${typeName(f.type)}", f.decl.name.span);
        if (value != null) { inside(() => show(value)); }
    }

    method show(m: TypedMethod, role: string) {
        here = places[m.symbol.module.rank];
        node("${describe(m.symbol)}${role}", m.symbol.decl.name.span);
        inside(() => show(m.body));
    }

    // --- Instructions ---

    method show(what: string, v: Variable) {
        node("${what} ${v.name}: ${typeName(v.type)}${if (v.isShared) ", partagée" else ""}", v.span);
    }

    method show(block: TypedBlock) {
        node("bloc", block.close);
        inside(() => { for (let s in block.statements) { show(s); } });
    }

    method show(statement: TypedStmt?) {
        if (statement == null) { println("${margin}rien"); } else { show(statement); }
    }

    method show(value: Value?) {
        if (value == null) { println("${margin}rien"); } else { show(value); }
    }

    method show(s: TypedStmt) {
        let span = s.span;
        let end = if (s.ends) ", sans suite" else "";
        match (s.kind) {
            Invalid => node("instruction incorrecte", span);
            Let(variable, value) => {
                let word = if (variable.isVar) "var" else "let";
                show(if (variable.isWeak) "weak ${word}" else word, variable);
                inside(() => show(value));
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
                node("instructions${end}", span);
                inside(() => show(block));
            }
            If(condition, body, otherwise) => {
                node("if${end}", span);
                inside(() => {
                    show(condition);
                    show(body);
                    if (otherwise != null) { show(otherwise); }
                });
            }
            While(condition, body) => {
                node("while${end}", span);
                inside(() => { show(condition); show(body); });
            }
            For(first, condition, step, body) => {
                node("for${end}", span);
                inside(() => { show(first); show(condition); show(step); show(body); });
            }
            ForEach(variable, second, values, body) => {
                node("parcours", span);
                inside(() => {
                    show("élément", variable);
                    if (second != null) { show("valeur", second); }
                    show(values);
                    show(body);
                });
            }
            Match(choice) => {
                node("choix${end}", span);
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

    method show(choice: TypedChoice) {
        node("match", choice.span);
        inside(() => {
            show(choice.value);
            for (var i = 0; i < choice.arms.length; i++) {
                let arm = choice.arms[i];
                node(if (arm.isElse) "else" else "cas", arm.span);
                let value = if (choice.values.length > 0) choice.values[i] else null;
                inside(() => {
                    for (let p in arm.patterns) { show(p); }
                    if (value != null) { show(value); } else { show(arm.body); }
                });
            }
        });
    }

    method show(p: TypedPattern) {
        match (p.kind) {
            Invalid => node("motif incorrect", p.span);
            Null => node("motif null", p.span);
            Value(value) => {
                node("motif valeur", p.span);
                inside(() => show(value));
            }
            Case(which, bindings) => {
                node("motif ${which.name.text}", p.span);
                inside(() => {
                    for (let b in bindings) {
                        let variable = b.variable;
                        if (variable != null) { show("donnée", variable); } else { node("donnée ignorée", b.span); }
                    }
                });
            }
        }
    }

    // --- Valeurs ---

    method showAll(list: Value[]) { for (let v in list) { show(v); } }

    method show(text: string, v: Value, children: Value[]) {
        node(text, v);
        inside(() => showAll(children));
    }

    method show(v: Value) {
        match (v.kind) {
            Invalid => node("valeur incorrecte", v);
            Integer(value) => node("entier ${value}", v);
            Decimal(value) => node("décimal ${value}", v);
            Boolean(value) => node("${value}", v);
            Character(code) => node("caractère ${code}", v);
            Text(value) => node("texte ${quoted(value)}", v);
            Null => node("null", v);
            This => node("this", v);
            Local(variable) => node("variable ${variable.name} ${here.of(variable.span)}", v);
            Insert(parts) => show("interpolation", v, parts);
            Field(base, field) => show("champ ${field.decl.name.text}", v, [base]);
            Length(base) => show("longueur", v, [base]);
            Call(receiver, target, args) => {
                let isGlobal = receiver == null && !target.decl.isConstructor;
                node("appel ${if (receiver != null) "." else ""}${describe(target)}"
                    + "${if (isGlobal) " de ${target.module.file}" else ""}", v);
                inside(() => {
                    if (receiver != null) { show(receiver); }
                    showAll(args);
                });
            }
            Builtin(receiver, name, args) => {
                node("appel intégré ${name}", v);
                inside(() => {
                    if (receiver != null) { show(receiver); }
                    showAll(args);
                });
            }
            Apply(callee, args) => {
                node("appel d'une valeur", v);
                inside(() => { show(callee); showAll(args); });
            }
            List(elements) => show("tableau", v, elements);
            Map(keys, values) => {
                node("dictionnaire", v);
                inside(() => {
                    for (var i = 0; i < keys.length; i++) { show(keys[i]); show(values[i]); }
                });
            }
            Index(base, index) => show("indice", v, [base, index]);
            Object(symbol, fields) => {
                node("objet ${symbol.label}", v);
                inside(() => {
                    for (let f in fields) {
                        node("champ ${f.name.text}", f.name.span);
                        inside(() => show(f.value));
                    }
                });
            }
            Case(which, args) => show("cas ${which.name.text}", v, args);
            Match(choice) => {
                node("choix", v);
                show(choice);
            }
            If(condition, values) => {
                node("if en valeur", v);
                inside(() => { show(condition); showAll(values); });
            }
            Lambda(lambda) => {
                node("fonction${if (lambda.usesThis) " avec this" else ""}", v);
                inside(() => show(lambda));
            }
            Unary(op, operand) => show("unaire ${opText(op)}", v, [operand]);
            Binary(op, left, right) => show("binaire ${opText(op)}", v, [left, right]);
            Unwrap(operand) => show("non null", v, [operand]);
            Convert(value) => show("conversion", v, [value]);
            Adapt(value) => show("adaptation", v, [value]);
        }
    }

    method show(l: Lambda) {
        let bound = l.bound;
        if (bound != null) { // évalué une seule fois, quand la fonction est créée
            show("lié", bound);
            inside(() => show(l.boundValue));
        }
        for (let c in l.captures) { node("garde ${c.name}", c.span); }
        for (let x in l.variables) { show("paramètre", x); }
        let block = l.statements;
        if (block != null) { show(block); } else { show(l.value); }
    }
}

private method(string) describe(m: MethodSymbol) {
    let params: string[] = [];
    for (var i = 0; i < m.params.length; i++) {
        params.push("${m.decl.params[i].name.text}: ${typeName(m.params[i])}");
    }
    let name = if (m.decl.isConstructor) "constructor" else m.decl.name.text;
    return "${name}(${params.join(", ")}) => ${typeName(m.result)}";
}

method showTypes(program: Declarations, typed: TypedProgram) {
    let places = program.modules.map(m => Places(m.source.text));
    TypePrinter { program: program, places: places, here: places[0] }.show(typed);
}
