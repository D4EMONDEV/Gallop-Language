// Une constante faite de lignes de longueurs différentes, comme [[1], [2, 3]], contient de vrais tableaux, rangés dans l'exécutable.
//
// Le programme les lit sur place. S'il garde l'un d'eux, le donne ou le renvoie, quelqu'un pourrait le modifier : il en reçoit donc une copie,
// et la constante ne change jamais. Cette passe cherche ces endroits, et y écrit la copie. Une variable « let » que l'on ne fait que lire
// ensuite n'en demande pas.
import ast;
import conversions;
import declarations;
import type;
import typed;

// Un tableau extensible, ou un tableau de taille fixe qui en contient.
method(bool) holdsRows(type: Type) { return isList(type) || sizeOf(type) != null && holdsRows(elementOf(type)); }

// La constante dont cette valeur est un élément, comme T dans T[1][0] ; null si elle vient d'ailleurs.
method(ConstantSymbol?) tableOf(v: Value) {
    return match (v.kind) {
        Constant(symbol) => symbol;
        Index(base, _) => tableOf(base);
        else => null;
    };
}

class RowKeeper {
    let typed: TypedProgram;
    let symbols: TypeSymbol[];
    private let sources: Value[Variable] = [];      // let ligne = T[1]; : ce qu'il faudra peut-être copier
    private let order: Variable[] = [];             // de la première déclarée à la dernière
    private let kept: bool[Variable] = [];          // celles que l'on ne fait pas que lire

    // Y a-t-il de telles constantes ?
    method(bool) run() {
        let members = symbols.map(s => s.statics.filter(c => !c.isVar())).flatten();
        if (!(typed.constants + members).any(c => c.reader == null && holdsRows(c.type))) { return false; }
        for (let t in typed.types) {
            for (let f in t.symbol.fields) { visit(t.defaults[f.index]); }
            for (let m in t.constructors + t.methods) { visit(m.body); }
        }
        for (let m in typed.methods + typed.tests) { visit(m.body); }
        // Une variable prise dans une autre a été déclarée après elle.
        while (order.length > 0) {
            let x = order.pop();
            if (kept.contains(x)) { take(sources[x]!); }
        }
        return true;
    }

    private method borrow(x: Variable, source: Value) {
        sources[x] = source;
        order.push(x);
    }

    // Fait-elle partie d'une constante, directement ou par une variable ?
    private method(bool) isRow(v: Value) { return holdsRows(v.type) && isInside(v); }
    private method(bool) isInside(v: Value) {
        return match (v.kind) {
            Constant => true;
            Local(x) => sources.contains(x);
            Index(base, _) => isInside(base);
            else => false;
        };
    }

    // On se sert de cette valeur sans la garder ni la modifier.
    private method read(v: Value) {
        if (!isRow(v)) { visit(v); return; }
        if (v.kind is Index(base, index)) { read(base); visit(index); }
    }

    // Cette partie d'une constante pourrait être gardée, ou modifiée.
    private method take(v: Value) {
        var root = v;
        while (root.kind is Index(base, _)) { root = base; }
        if (root.kind is Local(x)) { kept[x] = true; } else { v.kind = copyOf(newValue(v.span, v.type, v.kind)).kind; }
    }

    // Une copie qui ne partage aucun tableau avec v.
    private method(Value) copyOf(v: Value) {
        let element = elementOf(v.type);
        if (!holdsRows(element)) { return newValue(v.span, v.type, ValueKind.Builtin(v, "copy", [])); }
        let row = Variable { name: "ligne", span: v.span, type: element, owner: null };
        let each = Lambda { span: v.span, source: null };
        each.variables = [row];
        each.value = copyOf(newValue(v.span, element, ValueKind.Local(row)));
        row.owner = each;
        return newValue(v.span, v.type, ValueKind.Builtin(v, "map", [newValue(v.span, v.type, ValueKind.Lambda(each))]));
    }

    // Cette méthode de tableau ne fait-elle que lire le sien, sans en donner une ligne ?
    private method(bool) isReader(name: string, type: Type) {
        let element = elementOf(type);
        return match (name) {
            "contains", "indexOf", "lastIndexOf", "join" => true;
            "copy", "slice", "map", "filter", "find", "any", "all", "last", "pick", "sum", "min", "max", "toText", "intAt", "littleIntAt", "doubleAt",
            "littleDoubleAt" => !holdsRows(element);
            "flatten" => !holdsRows(elementOf(element));
            else => false;
        };
    }

    // --- Instructions ---

    private method visit(block: TypedBlock) { for (let s in block.statements) { visit(s); } }
    private method visit(s: TypedStmt?) { if (s != null) { visit(s); } }
    private method visit(v: Value?) { if (v != null) { visit(v); } }
    private method visitAll(values: Value[]) { for (let v in values) { visit(v); } }

    private method visit(s: TypedStmt) {
        match (s.kind) {
            Let(x, value) => {
                if (value != null && !x.isVar && isRow(value)) { read(value); borrow(x, value); } else { visit(value); }
            }
            Assign(target, _, value) => {
                if (target.kind is Index(base, index)) { visit(base); visit(index); } else { visit(target); }
                visit(value);
            }
            Evaluate(value) => visit(value);
            Nested(block) => visit(block);
            If(condition, body, otherwise) => { visit(condition); visit(body); visit(otherwise); }
            While(condition, body) => { visit(condition); visit(body); }
            For(first, condition, step, body) => { visit(first); visit(condition); visit(step); visit(body); }
            ForEach(x, second, values, body) => {
                read(values);
                if (isRow(values) && holdsRows(elementOf(values.type))) { borrow(second ?? x, values); }
                visit(body);
            }
            ForRange(_, range, body) => { visit(range); visit(body); }
            Match(choice) => visit(choice);
            Return(value) => visit(value);
            Give(value) => visit(value);
            Super(_, args) => visitAll(args);
            Throw(value) => visit(value);
            Try(body, handlers, last) => {
                visit(body);
                for (let h in handlers) { visit(h.body); }
                if (last != null) { visit(last); }
            }
            Invalid, Break, Continue => {}
        }
    }

    private method visit(range: TypedRange) { visit(range.first); visit(range.last); visit(range.step); }

    private method visit(choice: TypedChoice) {
        visit(choice.value);
        for (let arm in choice.arms) { visit(arm.body); visit(arm.value); }
    }

    // --- Valeurs ---

    private method visit(v: Value) {
        if (isRow(v)) { read(v); take(v); return; }
        match (v.kind) {
            Field(base, _) => visit(base);
            Length(base) => read(base);
            Access(_, value, result) => { visit(value); visit(result); }
            Call(receiver, _, args) => { visit(receiver); visitAll(args); }
            Builtin(receiver, name, args) => visitBuiltin(receiver, name, args);
            Random(range) => { if (range != null) { visit(range); } }
            Apply(callee, args) => { visit(callee); visitAll(args); }
            Insert(parts) => { for (let p in parts) { read(p); } }
            List(elements) => visitAll(elements);
            Repeat(value, count) => { visit(value); visit(count); }
            Map(keys, values) => { visitAll(keys); visitAll(values); }
            Index(base, index) => { read(base); visit(index); }
            Object(_, fields) => { for (let g in fields) { visit(g.value); } }
            With(base, fields, _) => { visit(base); for (let g in fields) { visit(g.value); } }
            Let(_, value) => visit(value);
            Is(value, _) => visit(value);
            Case(_, args) => visitAll(args);
            Match(choice) => visit(choice);
            If(condition, values) => { visit(condition); visitAll(values); }
            Otherwise(_, value, values) => { visit(value); visitAll(values); }
            OrLeave(_, value, values, exit) => { visit(value); visitAll(values); visit(exit); }
            Lambda(l) => { visit(l.boundValue); visit(l.value); if (let block = l.statements) { visit(block); } }
            Unary(_, operand) => visit(operand);
            Binary(op, left, right) => {
                if (op == Op.Equal || op == Op.NotEqual) { read(left); read(right); } else { visit(left); visit(right); }
            }
            Unwrap(operand) => visit(operand);
            Convert(value) => visit(value);
            Adapt(value) => visit(value);
            Invalid, Integer, Decimal, Boolean, Character, Text, Null, This, Super, Local, Constant, Static => {}
        }
    }

    private method visitBuiltin(receiver: Value?, name: string, args: Value[]) {
        if (receiver != null) { if (isRow(receiver) && isReader(name, receiver.type)) { read(receiver); } else { visit(receiver); } }
        // Celles-ci recopient les éléments de ce qu'on leur donne.
        let takesItems = name == "pushAll" || name == "insertAll" || name == JOIN;
        for (let a in args) {
            if (receiver == null && isPrintName(name) || takesItems && isRow(a) && !holdsRows(elementOf(a.type))) { read(a); } else { visit(a); }
        }
    }
}
